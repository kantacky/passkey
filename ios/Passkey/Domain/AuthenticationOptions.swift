import Foundation

struct AuthenticationOptions: nonisolated Decodable, Sendable {
    let challenge: String
    let rpId: String
    let allowCredentials: [CredentialDescriptor]?
    let userVerification: String?

    nonisolated init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        let container =
            (try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .publicKey)) ?? root
        challenge = try container.decode(String.self, forKey: .challenge)
        rpId = try container.decode(String.self, forKey: .rpId)
        allowCredentials = try container.decodeIfPresent(
            [CredentialDescriptor].self, forKey: .allowCredentials)
        userVerification = try container.decodeIfPresent(String.self, forKey: .userVerification)
    }

    private enum CodingKeys: String, CodingKey {
        case publicKey
        case challenge
        case rpId
        case allowCredentials
        case userVerification
    }
}
