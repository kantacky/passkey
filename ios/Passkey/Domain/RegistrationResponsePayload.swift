struct RegistrationResponsePayload: Sendable {
    let clientDataJSON: String
    let attestationObject: String
    let transports: [String]
}
