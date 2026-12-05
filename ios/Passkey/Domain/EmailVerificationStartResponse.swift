import Foundation

struct EmailVerificationStartResponse: Sendable {
    let id: UUID
    let secret: String
    let expiresAt: Date?
}
