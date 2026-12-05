import Foundation

struct DeletePasskeyResponse: nonisolated Decodable, Sendable {
    let allAcceptedCredentialIds: [String]

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(
            [String].self, forKey: .allAcceptedCredentialIds)
        {
            allAcceptedCredentialIds = value
        } else if let value = try container.decodeIfPresent(
            [String].self, forKey: .allAcceptedCredentialIDs)
        {
            allAcceptedCredentialIds = value
        } else if let value = try container.decodeIfPresent([String].self, forKey: .credentialIDs) {
            allAcceptedCredentialIds = value
        } else {
            allAcceptedCredentialIds = []
        }
    }

    private enum CodingKeys: String, CodingKey {
        case allAcceptedCredentialIds
        case allAcceptedCredentialIDs
        case credentialIDs
    }
}
