import Foundation

enum VerificationStatus: String, nonisolated Codable, Sendable {
    case pending
    case verified
    case consumed
    case expired
}
