public import Domain
import Foundation
import Logging
import WebAuthn

/// 認証器が作ったパスキーを検証して保存する。チャレンジの用途により、
/// アカウント作成・パスキー追加・アカウント回復の完了のいずれかになる
public struct FinishRegistrationUseCase: Sendable {
  static let maximumCredentialIDLength = 1023

  let repository: any AuthRepository
  let mailOutbox: any MailOutbox
  let webAuthn: WebAuthnManager
  let configuration: AuthConfiguration
  let challengeVerifier: WebAuthnChallengeVerifier
  let reauthentication: ReauthenticationPolicy
  let sessionIssuer: SessionIssuer
  let mailComposer: MailComposer
  let presenter: PasskeyPresenter
  let events: SecurityEventLogger
  let now: @Sendable () -> Date

  public func execute(
    input: RegistrationCredentialInput,
    flowSecret: String?,
    context authenticatedContext: AuthenticatedContext?,
    userAgent: String?,
    country: String? = nil,
    client: ClientKind
  ) async throws -> RegistrationResult {
    guard !input.rawID.isEmpty, input.rawID.count <= Self.maximumCredentialIDLength,
      input.rawID.pkBase64URLEncodedString() == input.id
    else {
      throw AuthError.verificationFailed
    }
    let clientData = try await challengeVerifier.verify(
      clientDataJSON: input.clientDataJSON, expectedType: "webauthn.create")
    guard
      let attestation = WebAuthnBinaryInspector.attestationMetadata(
        attestationObject: input.attestationObject),
      attestation.backupEligible || !attestation.backupState,
      attestation.userVerified
    else {
      throw AuthError.verificationFailed
    }

    let stored = clientData.stored
    var signupFlow: EmailVerification?
    var context: AuthenticatedContext?
    switch stored.purpose {
    case .signup:
      guard let flowSecret,
        let flow = try await repository.emailVerification(
          secretHash: SecurityUtils.sha256(flowSecret)),
        flow.id == stored.flowID,
        flow.purpose == .signup,
        flow.status(at: now()) == .verified
      else {
        throw AuthError.invalidChallenge
      }
      signupFlow = flow
    case .addPasskey, .recovery:
      guard let authenticatedContext,
        authenticatedContext.session.id == stored.sessionID,
        authenticatedContext.user.id == stored.userID
      else {
        throw AuthError.invalidChallenge
      }
      if stored.purpose == .addPasskey {
        try reauthentication.require(authenticatedContext)
      } else {
        guard authenticatedContext.session.kind == .recovery else {
          throw AuthError.invalidChallenge
        }
      }
      context = authenticatedContext
    case .authentication:
      throw AuthError.invalidChallenge
    }

    guard let userHandle = stored.userHandle else { throw AuthError.invalidChallenge }
    let credential = try await verifyAttestation(input: input, challenge: clientData.challenge)
    guard let alg = WebAuthnBinaryInspector.coseAlgorithm(publicKey: Data(credential.publicKey)),
      WebAuthnPolicy.supportedCredentialParameters.map(\.alg.rawValue).contains(alg)
    else {
      throw AuthError.verificationFailed
    }

    let device = SecurityUtils.deviceLabel(userAgent: userAgent, client: client)
    let current = now()
    func makePasskey(userID: UUID) -> Passkey {
      Passkey(
        id: input.rawID,
        userID: userID,
        publicKey: Data(credential.publicKey),
        alg: alg,
        signCount: Int64(credential.signCount),
        aaguid: credential.aaguid?.id,
        transports: input.transports,
        uvInitialized: true,
        backupEligible: credential.backupEligible,
        backupState: credential.isBackedUp,
        createdAt: current,
        lastUsedAt: current
      )
    }

    if let flow = signupFlow {
      let user = User(
        id: SecurityUtils.uuidv7(at: current), userHandle: userHandle, email: flow.email,
        createdAt: current)
      let passkey = makePasskey(userID: user.id)
      let issued = sessionIssuer.issue(userID: user.id, kind: .normal, deviceLabel: device)
      switch try await repository.createUserWithPasskeyAndSession(
        user: user, passkey: passkey, session: issued.session, consumeFlowID: flow.id,
        consumedAt: current)
      {
      case .success: break
      case .emailTaken: throw AuthError.emailTaken
      case .credentialExists: throw AuthError.credentialExists
      case .flowUnavailable: throw AuthError.flowExpired
      }
      events.record("signup_completed", ["user_id": "\(user.id.uuidString)"])
      return RegistrationResult(
        user: user, passkey: passkey, presentation: presenter.present(passkey),
        issuedSession: issued)
    }

    guard let context else { throw AuthError.unauthenticated }
    let passkey = makePasskey(userID: context.user.id)

    if context.session.kind == .recovery {
      var user = context.user
      user.recoveredAt = current
      let issued = sessionIssuer.issue(
        userID: user.id, kind: .normal, fromRecovery: true, deviceLabel: device)
      switch try await repository.completeRecovery(
        passkey: passkey, recoverySessionID: context.session.id, newSession: issued.session,
        recoveredAt: current)
      {
      case .success: break
      case .credentialExists: throw AuthError.credentialExists
      case .emailTaken, .flowUnavailable: throw AuthError.verificationFailed
      }
      events.record("recovery_completed", ["user_id": "\(user.id.uuidString)"])
      await mailOutbox.enqueue(
        mailComposer.notification(
          email: user.email, operation: "アカウント回復の完了", deviceLabel: device, country: country))
      return RegistrationResult(
        user: user, passkey: passkey, presentation: presenter.present(passkey),
        issuedSession: issued)
    }

    switch try await repository.addPasskey(passkey) {
    case .success: break
    case .credentialExists: throw AuthError.credentialExists
    case .emailTaken, .flowUnavailable: throw AuthError.verificationFailed
    }
    events.record("passkey_added", ["user_id": "\(context.user.id.uuidString)"])
    await mailOutbox.enqueue(
      mailComposer.notification(
        email: context.user.email, operation: "パスキー追加", deviceLabel: device, country: country))
    return RegistrationResult(
      user: context.user, passkey: passkey, presentation: presenter.present(passkey),
      issuedSession: nil)
  }

  private func verifyAttestation(input: RegistrationCredentialInput, challenge: Data)
    async throws -> Credential
  {
    let credential = RegistrationCredential(
      id: URLEncodedBase64(input.id),
      type: .publicKey,
      rawID: [UInt8](input.rawID),
      attestationResponse: AuthenticatorAttestationResponse(
        clientDataJSON: [UInt8](input.clientDataJSON),
        attestationObject: [UInt8](input.attestationObject)
      )
    )
    do {
      return try await webAuthn.finishRegistration(
        challenge: [UInt8](challenge),
        credentialCreationData: credential,
        requireUserVerification: true,
        supportedPublicKeyAlgorithms: WebAuthnPolicy.supportedCredentialParameters,
        confirmCredentialIDNotRegisteredYet: { idString in
          guard let bytes = Data(pkBase64URL: idString) else { return false }
          return try await repository.passkey(credentialID: bytes) == nil
        }
      )
    } catch let error as WebAuthnError where error == .credentialIDAlreadyExists {
      throw AuthError.credentialExists
    } catch {
      throw AuthError.verificationFailed
    }
  }
}
