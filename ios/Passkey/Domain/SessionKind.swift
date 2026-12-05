import Foundation

enum SessionKind: String, nonisolated Codable, Sendable {
    case normal
    case recovery
}
