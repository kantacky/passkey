import Foundation

struct RegistrationOptions: nonisolated Decodable, Sendable {
    let challenge: String
    let rp: RelyingParty
    let user: WebAuthnUser
    let pubKeyCredParams: [PublicKeyCredentialParameters]
    let excludeCredentials: [CredentialDescriptor]?

    nonisolated init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        let container =
            (try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .publicKey)) ?? root
        challenge = try container.decode(String.self, forKey: .challenge)
        rp = try container.decode(RelyingParty.self, forKey: .rp)
        user = try container.decode(WebAuthnUser.self, forKey: .user)
        pubKeyCredParams = try container.decode(
            [PublicKeyCredentialParameters].self, forKey: .pubKeyCredParams)
        excludeCredentials = try container.decodeIfPresent(
            [CredentialDescriptor].self, forKey: .excludeCredentials)
    }

    private enum CodingKeys: String, CodingKey {
        case publicKey
        case challenge
        case rp
        case user
        case pubKeyCredParams
        case excludeCredentials
    }
}
