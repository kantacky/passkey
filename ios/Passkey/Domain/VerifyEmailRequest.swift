import Foundation

struct VerifyEmailRequest: nonisolated Encodable, Sendable {
    let token: String?
    let code: String?

    static func token(_ token: String) -> Self {
        Self(token: token, code: nil)
    }

    static func code(_ code: String) -> Self {
        Self(token: nil, code: code)
    }
}
