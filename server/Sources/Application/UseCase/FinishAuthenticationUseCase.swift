public import Domain
import Foundation
import Logging
import WebAuthn

/// パスキーの署名を検証してサインインする。失敗は IP ごとに数え、多すぎれば `rate_limited`
public struct FinishAuthenticationUseCase: Sendable {
  static let maximumFailuresPerIPPerHour = 30

  let repository: any AuthRepository
  let webAuthn: WebAuthnManager
  let configuration: AuthConfiguration
  let challengeVerifier: WebAuthnChallengeVerifier
  let sessionIssuer: SessionIssuer
  let rateLimiter: RateLimiter
  let events: SecurityEventLogger
  let now: @Sendable () -> Date

  /// - Parameter context: サインイン中なら、そのセッションを置き換える
  public func execute(
    input: AuthenticationCredentialInput,
    context: AuthenticatedContext?,
    ip: String,
    userAgent: String?,
    client: ClientKind
  ) async throws -> AuthenticationResult {
    do {
      return try await authenticate(
        input: input, context: context, userAgent: userAgent, client: client)
    } catch {
      let current = now()
      let failures = try? await rateLimiter.hit(
        "authentication_fail:ip:\(SecurityUtils.normalizeClientIP(ip))", at: current)
      events.record("authentication_failed")
      if let failures, failures > Self.maximumFailuresPerIPPerHour {
        throw RateLimiter.rateLimited(at: current)
      }
      throw error
    }
  }

  private func authenticate(
    input: AuthenticationCredentialInput,
    context: AuthenticatedContext?,
    userAgent: String?,
    client: ClientKind
  ) async throws -> AuthenticationResult {
    guard input.rawID.pkBase64URLEncodedString() == input.id else {
      throw AuthError.verificationFailed
    }
    let clientData = try await challengeVerifier.verify(
      clientDataJSON: input.clientDataJSON, expectedType: "webauthn.get")

    guard let passkey = try await repository.passkey(credentialID: input.rawID) else {
      throw AuthError.unknownCredential
    }
    guard let userHandle = input.userHandle, !userHandle.isEmpty,
      let user = try await repository.user(userHandle: userHandle),
      user.id == passkey.userID
    else {
      throw AuthError.verificationFailed
    }
    guard clientData.stored.purpose == .authentication else { throw AuthError.invalidChallenge }

    let assertion = AuthenticationCredential(
      id: URLEncodedBase64(input.id),
      rawID: [UInt8](input.rawID),
      response: AuthenticatorAssertionResponse(
        clientDataJSON: [UInt8](input.clientDataJSON),
        authenticatorData: [UInt8](input.authenticatorData),
        signature: [UInt8](input.signature),
        userHandle: input.userHandle.map { [UInt8]($0) },
        attestationObject: input.attestationObject.map { [UInt8]($0) }
      ),
      authenticatorAttachment: input.authenticatorAttachment.map { .init($0) },
      type: .publicKey
    )
    let verified: VerifiedAuthentication
    do {
      verified = try webAuthn.finishAuthentication(
        credential: assertion,
        expectedChallenge: [UInt8](clientData.challenge),
        credentialPublicKey: [UInt8](passkey.publicKey),
        credentialCurrentSignCount: 0,
        requireUserVerification: true
      )
    } catch {
      throw AuthError.verificationFailed
    }
    // 登録時に同期できなかった認証器が、後から同期可能を名乗ることはない
    guard (verified.credentialDeviceType == .multiDevice) == passkey.backupEligible else {
      throw AuthError.verificationFailed
    }

    let current = now()
    let newSignCount = Int64(verified.newSignCount)
    let anomaly = passkey.isSignCountAnomaly(newSignCount: newSignCount)
    if anomaly {
      events.record("sign_count_anomaly", ["user_id": "\(passkey.userID.uuidString)"])
    }
    try await repository.updatePasskeyAuthentication(
      credentialID: passkey.id,
      newSignCount: newSignCount,
      signCountAnomalyAt: anomaly ? current : nil,
      backupState: verified.credentialBackedUp,
      lastUsedAt: current
    )

    if let context {
      try await repository.deleteSession(id: context.session.id)
    }
    let issued = sessionIssuer.issue(
      userID: user.id, kind: .normal,
      deviceLabel: SecurityUtils.deviceLabel(userAgent: userAgent, client: client))
    try await repository.createSession(
      issued.session, maximumPerUser: configuration.maximumSessionsPerUser)
    events.record("sign_in_succeeded", ["user_id": "\(user.id.uuidString)"])
    return AuthenticationResult(user: user, session: issued)
  }
}
