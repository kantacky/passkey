nonisolated struct AuthenticationOptions: Sendable, Equatable {
    let challenge: String
    let rpId: String
    let allowCredentials: [CredentialDescriptor]?
    let userVerification: String?
}
