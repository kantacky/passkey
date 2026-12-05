nonisolated struct RegistrationFinishRequest: Sendable, Equatable {
    let id: String
    let rawId: String
    let type: String
    let response: RegistrationResponsePayload
}
