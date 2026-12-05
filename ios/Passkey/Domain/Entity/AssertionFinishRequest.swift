nonisolated struct AssertionFinishRequest: Sendable, Equatable {
    let id: String
    let rawId: String
    let type: String
    let response: AssertionResponsePayload
}
