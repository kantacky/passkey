nonisolated struct AssertionResponsePayload: Sendable, Equatable {
    let clientDataJSON: String
    let authenticatorData: String
    let signature: String
    let userHandle: String
}
