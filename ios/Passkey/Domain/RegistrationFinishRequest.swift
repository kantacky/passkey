import Foundation

struct RegistrationFinishRequest: nonisolated Encodable, Sendable {
    let id: String
    let rawId: String
    let type: String
    let response: RegistrationResponsePayload
}
