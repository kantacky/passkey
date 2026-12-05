struct RegistrationOptions: Sendable {
    let challenge: String
    let rp: RelyingParty
    let user: WebAuthnUser
    let pubKeyCredParams: [PublicKeyCredentialParameters]
    let excludeCredentials: [CredentialDescriptor]?
}
