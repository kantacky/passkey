public import Domain
import Foundation
import WebAuthn

/// パスキー登録の options を作り、チャレンジを保存する。
/// 新規登録（確認済みフローのシークレット）、パスキー追加（本人確認済みのセッション）、
/// アカウント回復（回復セッション）のどれか 1 つの資格で呼ぶ
public struct GetRegistrationOptionsUseCase: Sendable {
  let repository: any AuthRepository
  let webAuthn: WebAuthnManager
  let configuration: AuthConfiguration
  let reauthentication: ReauthenticationPolicy
  let now: @Sendable () -> Date

  public func execute(flowSecret: String?, context: AuthenticatedContext?) async throws
    -> RegistrationOptionsData
  {
    guard (flowSecret == nil) != (context == nil) else { throw AuthError.invalidRequest() }
    let current = now()
    let email: String
    let userHandle: Data
    let purpose: ChallengePurpose
    var userID: UUID?
    var sessionID: UUID?
    var flowID: UUID?
    var exclude: [PublicKeyCredentialDescriptor] = []

    if let flowSecret {
      guard
        let flow = try await repository.emailVerification(
          secretHash: SecurityUtils.sha256(flowSecret))
      else { throw AuthError.unauthenticated }
      guard flow.purpose == .signup, flow.status(at: current) == .verified else {
        throw AuthError.flowExpired
      }
      email = flow.email
      userHandle = SecurityUtils.randomBytes(count: 64)
      purpose = .signup
      flowID = flow.id
    } else if let context {
      email = context.user.email
      userHandle = context.user.userHandle
      userID = context.user.id
      sessionID = context.session.id
      switch context.session.kind {
      case .normal:
        try reauthentication.require(context)
        purpose = .addPasskey
      case .recovery:
        purpose = .recovery
      }
      exclude = try await repository.passkeys(userID: context.user.id).map {
        PublicKeyCredentialDescriptor(id: [UInt8]($0.id), transports: $0.transports.map { .init($0) })
      }
    } else {
      throw AuthError.unauthenticated
    }

    let options = webAuthn.beginRegistration(
      user: PublicKeyCredentialUserEntity(id: [UInt8](userHandle), name: email, displayName: email),
      timeout: WebAuthnPolicy.ceremonyTimeout,
      attestation: .none,
      publicKeyCredentialParameters: WebAuthnPolicy.supportedCredentialParameters,
      authenticatorSelection: AuthenticatorSelection(
        residentKey: .required, userVerification: .required)
    )
    try await repository.insertChallenge(
      WebAuthnChallenge(
        id: SecurityUtils.uuidv7(at: current),
        challenge: Data(options.challenge),
        purpose: purpose,
        userID: userID,
        sessionID: sessionID,
        flowID: flowID,
        userHandle: userHandle,
        expiresAt: current.addingTimeInterval(configuration.challengeLifetime)
      ))
    return RegistrationOptionsData(options: options, excludeCredentials: exclude)
  }
}
