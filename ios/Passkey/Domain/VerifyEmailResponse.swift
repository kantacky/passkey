struct VerifyEmailResponse: Sendable {
    let status: VerificationStatus?
    let session: SessionResponse?
    let email: String?
}
