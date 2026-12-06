import Domain
import Foundation
import WebAuthn

/// パスキーでのサインインの options を作り、チャレンジを保存する（discoverable credential 前提）
public struct GetAuthenticationOptionsUseCase: Sendable {
  let repository: any AuthRepository
  let webAuthn: WebAuthnManager
  let configuration: AuthConfiguration
  let now: @Sendable () -> Date

  public func execute() async throws -> AuthenticationOptionsData {
    let current = now()
    let options = webAuthn.beginAuthentication(
      timeout: WebAuthnPolicy.ceremonyTimeout,
      allowCredentials: [],
      userVerification: .required
    )
    try await repository.insertChallenge(
      WebAuthnChallenge(
        id: SecurityUtils.uuidv7(at: current),
        challenge: Data(options.challenge),
        purpose: .authentication,
        expiresAt: current.addingTimeInterval(configuration.challengeLifetime)
      ))
    return AuthenticationOptionsData(options: options)
  }
}
