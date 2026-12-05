import Foundation

struct User: Sendable {
    let id: UUID
    let email: String
    let userHandle: String
    let kind: SessionKind
    let recoveredAt: Date?
}
