import Foundation

nonisolated struct UserSession: Identifiable, Sendable, Equatable {
    let id: UUID
    let deviceLabel: String
    let createdAt: Date
    let lastSeenAt: Date
    let current: Bool
}
