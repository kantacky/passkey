import Foundation

nonisolated struct User: Sendable, Equatable {
    let id: UUID
    let email: String
    let userHandle: String
    let kind: SessionKind
    let recoveredAt: Date?
}
