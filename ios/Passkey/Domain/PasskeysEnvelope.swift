import Foundation

struct PasskeysEnvelope: nonisolated Decodable, Sendable {
    let passkeys: [PasskeyCredential]

    nonisolated init(from decoder: any Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
            let passkeys = try? container.decode([PasskeyCredential].self)
        {
            self.passkeys = passkeys
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        passkeys = try container.decode([PasskeyCredential].self, forKey: .passkeys)
    }

    private enum CodingKeys: String, CodingKey {
        case passkeys
    }
}
