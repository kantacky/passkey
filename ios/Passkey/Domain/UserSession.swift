import Foundation

struct UserSession: Identifiable, Sendable {
    let id: UUID
    let deviceLabel: String
    let createdAt: Date
    let lastSeenAt: Date
    let current: Bool
}
