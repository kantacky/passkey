import Foundation

enum VerificationPurpose: String, nonisolated Codable, Sendable {
    case signup
    case recovery
    case emailChange = "email_change"
}
