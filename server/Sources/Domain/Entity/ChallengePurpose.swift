/// WebAuthn チャレンジの用途
public enum ChallengePurpose: String, Codable, Sendable, Equatable {
  case signup
  case addPasskey = "add_passkey"
  case recovery
  case authentication
}
