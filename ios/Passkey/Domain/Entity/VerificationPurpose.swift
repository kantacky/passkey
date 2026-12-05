nonisolated enum VerificationPurpose: String, Sendable, Equatable {
    case signup
    case recovery
    case emailChange = "email_change"
    case reauthentication
}
