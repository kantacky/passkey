import Foundation

struct SessionResponse: nonisolated Decodable, Sendable {
    let token: String

    nonisolated init(token: String) {
        self.token = token
    }

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let token = try container.decodeIfPresent(String.self, forKey: .token) {
            self.token = token
            return
        }
        if let nested = try container.decodeIfPresent(SessionResponse.self, forKey: .session) {
            self = nested
            return
        }
        throw DecodingError.keyNotFound(
            CodingKeys.token,
            DecodingError.Context(
                codingPath: decoder.codingPath, debugDescription: "session token is missing")
        )
    }

    private enum CodingKeys: String, CodingKey {
        case token
        case session
    }
}
