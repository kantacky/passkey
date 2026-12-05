nonisolated struct RegistrationResponsePayload: Sendable, Equatable {
    let clientDataJSON: String
    let attestationObject: String
    let transports: [String]
}
