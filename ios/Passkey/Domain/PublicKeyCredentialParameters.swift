import Foundation

struct PublicKeyCredentialParameters: nonisolated Codable, Sendable {
    let type: String
    let alg: Int
}
