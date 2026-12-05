import Foundation

struct AssertionFinishRequest: nonisolated Encodable, Sendable {
    let id: String
    let rawId: String
    let type: String
    let response: AssertionResponsePayload
}
