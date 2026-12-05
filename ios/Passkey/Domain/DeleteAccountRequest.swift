import Foundation

struct DeleteAccountRequest: nonisolated Encodable, Sendable {
    let email: String
}
