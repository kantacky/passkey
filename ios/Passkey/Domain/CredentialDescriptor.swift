struct CredentialDescriptor: Sendable {
    let type: String
    let id: String
    let transports: [String]?
}
