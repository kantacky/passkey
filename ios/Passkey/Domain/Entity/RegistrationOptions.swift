nonisolated struct RegistrationOptions: Sendable, Equatable {
    let challenge: String
    let rp: RelyingParty
    let user: WebAuthnUser
    let pubKeyCredParams: [PublicKeyCredentialParameters]
    let excludeCredentials: [CredentialDescriptor]?
}
