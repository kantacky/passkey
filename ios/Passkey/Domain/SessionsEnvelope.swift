import Foundation

struct SessionsEnvelope: nonisolated Decodable, Sendable {
    let sessions: [UserSession]

    nonisolated init(from decoder: any Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
            let sessions = try? container.decode([UserSession].self)
        {
            self.sessions = sessions
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try container.decode([UserSession].self, forKey: .sessions)
    }

    private enum CodingKeys: String, CodingKey {
        case sessions
    }
}
