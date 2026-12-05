import Foundation

struct EmailVerificationStatusResponse: nonisolated Decodable, Sendable {
    let status: VerificationStatus
}
