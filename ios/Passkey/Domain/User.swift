import Foundation

struct User: nonisolated Decodable, Sendable {
    let id: UUID
    let email: String
    let userHandle: String
    let kind: SessionKind
    let recoveredAt: Date?
}
