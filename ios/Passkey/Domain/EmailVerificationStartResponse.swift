import Foundation

struct EmailVerificationStartResponse: nonisolated Decodable, Sendable {
    let id: UUID
    let secret: String
    let expiresAt: Date?

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let id = try container.decodeIfPresent(UUID.self, forKey: .id) {
            self.id = id
        } else if let id = try container.decodeIfPresent(UUID.self, forKey: .flowId) {
            self.id = id
        } else if let id = try container.decodeIfPresent(UUID.self, forKey: .flowID) {
            self.id = id
        } else {
            throw DecodingError.keyNotFound(
                CodingKeys.id,
                DecodingError.Context(
                    codingPath: decoder.codingPath, debugDescription: "flow id is missing"))
        }
        if let secret = try container.decodeIfPresent(String.self, forKey: .secret) {
            self.secret = secret
        } else if let secret = try container.decodeIfPresent(String.self, forKey: .flowSecret) {
            self.secret = secret
        } else {
            throw DecodingError.keyNotFound(
                CodingKeys.secret,
                DecodingError.Context(
                    codingPath: decoder.codingPath, debugDescription: "flow secret is missing"))
        }
        expiresAt = try container.decodeIfPresent(Date.self, forKey: .expiresAt)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case flowId
        case flowID
        case secret
        case flowSecret
        case expiresAt
    }
}
