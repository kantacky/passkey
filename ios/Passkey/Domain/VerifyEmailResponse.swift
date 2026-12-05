import Foundation

struct VerifyEmailResponse: nonisolated Decodable, Sendable {
    let status: VerificationStatus?
    let session: SessionResponse?
    let email: String?

    nonisolated init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(VerificationStatus.self, forKey: .status)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        if let session = try container.decodeIfPresent(SessionResponse.self, forKey: .session) {
            self.session = session
        } else if let token = try container.decodeIfPresent(String.self, forKey: .sessionToken) {
            session = SessionResponse(token: token)
        } else if let token = try container.decodeIfPresent(String.self, forKey: .token) {
            session = SessionResponse(token: token)
        } else {
            session = nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case status
        case session
        case sessionToken
        case token
        case email
    }
}
