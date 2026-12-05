struct RegistrationFinishRequest: Sendable {
    let id: String
    let rawId: String
    let type: String
    let response: RegistrationResponsePayload
}
