import Foundation

struct PasskeyCredential: nonisolated Decodable, Identifiable, Sendable {
    let id: String
    let name: String?
    let aaguid: UUID?
    let providerName: String?
    let customName: String?
    let iconLight: String?
    let iconDark: String?
    let transports: [String]?
    let backupEligible: Bool
    let backupState: Bool
    let createdAt: Date
    let lastUsedAt: Date?
}
