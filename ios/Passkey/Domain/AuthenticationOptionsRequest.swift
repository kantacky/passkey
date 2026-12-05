import Foundation

struct AuthenticationOptionsRequest: nonisolated Encodable, Sendable {
    let reauth: Bool
}
