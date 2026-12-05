import Foundation

struct WebAuthnUser: nonisolated Codable, Sendable {
    let id: String
    let name: String
    let displayName: String
}
