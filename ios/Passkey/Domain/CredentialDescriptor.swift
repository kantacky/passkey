import Foundation

struct CredentialDescriptor: nonisolated Codable, Sendable {
    let type: String
    let id: String
    let transports: [String]?
}
