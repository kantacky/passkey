struct AuthenticationOptions: Sendable {
    let challenge: String
    let rpId: String
    let allowCredentials: [CredentialDescriptor]?
    let userVerification: String?
}
