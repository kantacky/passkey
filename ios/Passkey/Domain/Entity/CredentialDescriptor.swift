nonisolated struct CredentialDescriptor: Sendable, Equatable {
    let type: String
    let id: String
    let transports: [String]?
}
