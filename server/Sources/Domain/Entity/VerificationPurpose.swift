/// メールでの確認の目的
public enum VerificationPurpose: String, Codable, Sendable, Equatable, CaseIterable {
  case signup
  case recovery
  case emailChange = "email_change"
  case reauthentication
}
