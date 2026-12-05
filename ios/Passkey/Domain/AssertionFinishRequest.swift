struct AssertionFinishRequest: Sendable {
    let id: String
    let rawId: String
    let type: String
    let response: AssertionResponsePayload
}
