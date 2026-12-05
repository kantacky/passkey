import Foundation

struct RegistrationFinishResponse: nonisolated Decodable, Sendable {
    let token: String?
    let passkey: PasskeyCredential?

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let token = try container.decodeIfPresent(String.self, forKey: .token) {
            self.token = token
        } else if let session = try container.decodeIfPresent(
            SessionResponse.self, forKey: .session)
        {
            token = session.token
        } else {
            token = nil
        }
        passkey = try container.decodeIfPresent(PasskeyCredential.self, forKey: .passkey)
    }

    private enum CodingKeys: String, CodingKey {
        case token
        case session
        case passkey
    }
}
