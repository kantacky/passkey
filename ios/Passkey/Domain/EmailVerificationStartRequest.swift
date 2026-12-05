import Foundation

struct EmailVerificationStartRequest: nonisolated Encodable, Sendable {
    let email: String
    let purpose: VerificationPurpose
}
