struct AssertionResponsePayload: Sendable {
    let clientDataJSON: String
    let authenticatorData: String
    let signature: String
    let userHandle: String
}
