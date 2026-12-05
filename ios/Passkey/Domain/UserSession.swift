import Foundation

struct UserSession: nonisolated Decodable, Identifiable, Sendable {
    let id: UUID
    let deviceLabel: String
    let createdAt: Date
    let lastSeenAt: Date
    let current: Bool

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        deviceLabel = try container.decode(String.self, forKey: .deviceLabel)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        lastSeenAt = try container.decode(Date.self, forKey: .lastSeenAt)
        current =
            try container.decodeIfPresent(Bool.self, forKey: .current)
            ?? container.decodeIfPresent(Bool.self, forKey: .isCurrent)
            ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case deviceLabel
        case createdAt
        case lastSeenAt
        case current
        case isCurrent
    }
}
