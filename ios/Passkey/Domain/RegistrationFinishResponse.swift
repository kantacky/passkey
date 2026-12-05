struct RegistrationFinishResponse: Sendable {
    let token: String?
    let passkey: PasskeyCredential?
}
