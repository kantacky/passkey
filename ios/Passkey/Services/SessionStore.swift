import Foundation
import Security

protocol SessionStore: Sendable {
    nonisolated func sessionToken() -> String?
    nonisolated func saveSessionToken(_ token: String) throws
    nonisolated func deleteSessionToken() throws
    nonisolated func activeFlow() -> (id: UUID, secret: String)?
    nonisolated func saveActiveFlow(id: UUID, secret: String) throws
    nonisolated func deleteActiveFlow() throws
}
