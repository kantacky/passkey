import Domain
import Foundation

/// clientDataJSON を検証し、対応するチャレンジを 1 回だけ消費する
struct WebAuthnChallengeVerifier: Sendable {
  struct VerifiedClientData {
    var challenge: Data
    var stored: WebAuthnChallenge
  }

  let configuration: AuthConfiguration
  let repository: any AuthRepository
  let now: @Sendable () -> Date

  func verify(clientDataJSON: Data, expectedType: String) async throws -> VerifiedClientData {
    let challenge = try validateClientData(clientDataJSON, expectedType: expectedType)
    guard let stored = try await repository.consumeChallenge(challenge), stored.expiresAt > now()
    else {
      throw AuthError.invalidChallenge
    }
    return VerifiedClientData(challenge: challenge, stored: stored)
  }

  func validateClientData(_ bytes: Data, expectedType: String) throws -> Data {
    struct ClientData: Decodable {
      var type: String
      var challenge: String
      var origin: String
      var crossOrigin: Bool?
    }
    guard let decoded = try? JSONDecoder().decode(ClientData.self, from: bytes) else {
      throw AuthError.verificationFailed
    }
    guard decoded.type == expectedType else { throw AuthError.verificationFailed }
    guard decoded.origin == configuration.origin else { throw AuthError.originMismatch }
    guard decoded.crossOrigin != true else { throw AuthError.verificationFailed }
    guard let challenge = Data(pkBase64URL: decoded.challenge) else {
      throw AuthError.invalidChallenge
    }
    return challenge
  }
}
