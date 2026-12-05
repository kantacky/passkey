#if DEBUG
    import Foundation

    struct PreviewAPIClient: APIClient {
        var user = User.preview
        var passkeys = PasskeyCredential.previews
        var sessions = UserSession.previews

        func startEmailVerification(email: String, purpose: VerificationPurpose) async throws
            -> EmailVerificationStartResponse
        { throw APIError.invalidResponse }
        func emailVerificationStatus(id: UUID, secret: String) async throws
            -> EmailVerificationStatusResponse
        { throw APIError.invalidResponse }
        func verifyEmail(
            id: UUID, secret: String, request: VerifyEmailRequest, includeSession: Bool
        ) async throws -> VerifyEmailResponse { throw APIError.invalidResponse }
        func registrationOptions(flowSecret: String?) async throws -> RegistrationOptions {
            throw APIError.invalidResponse
        }
        func register(_ request: RegistrationFinishRequest, flowSecret: String?) async throws
            -> RegistrationFinishResponse
        { throw APIError.invalidResponse }
        func authenticationOptions(reauth: Bool) async throws -> AuthenticationOptions {
            throw APIError.invalidResponse
        }
        func authenticate(_ request: AssertionFinishRequest) async throws -> SessionResponse {
            throw APIError.invalidResponse
        }
        func me() async throws -> User { user }
        func passkeys() async throws -> [PasskeyCredential] { passkeys }
        func renamePasskey(id: String, name: String?) async throws -> PasskeyCredential {
            throw APIError.invalidResponse
        }
        func deletePasskey(id: String) async throws -> DeletePasskeyResponse {
            throw APIError.invalidResponse
        }
        func sessions() async throws -> [UserSession] { sessions }
        func signOut() async throws {}
        func revokeSession(id: UUID) async throws {}
        func revokeOtherSessions() async throws {}
        func deleteAccount(email: String) async throws {}
    }

    struct PreviewPasskeyService: PasskeyService {
        func createPasskey(options: RegistrationOptions) async throws -> RegistrationFinishRequest {
            throw PasskeyServiceError.cancelled
        }
        func assertPasskey(options: AuthenticationOptions, presentation: AssertionPresentation)
            async throws -> AssertionFinishRequest
        { throw PasskeyServiceError.cancelled }
        func cancelCurrentRequest() {}
    }

    struct PreviewCredentialSignalService: CredentialSignalService {
        func reportUnknownCredential(credentialID: Data) async throws {}
        func reportAllAcceptedCredentials(userHandle: Data, acceptedCredentialIDs: [Data])
            async throws
        {}
        func reportUserDetailsUpdate(userHandle: Data, newName: String) async throws {}
    }

    struct PreviewSessionStore: SessionStore {
        nonisolated func sessionToken() -> String? { "preview-token" }
        nonisolated func saveSessionToken(_ token: String) throws {}
        nonisolated func deleteSessionToken() throws {}
        nonisolated func activeFlow() -> (id: UUID, secret: String)? { nil }
        nonisolated func saveActiveFlow(id: UUID, secret: String) throws {}
        nonisolated func deleteActiveFlow() throws {}
    }

    extension AppModel {
        static func preview(state: State = .authenticated(.preview)) -> AppModel {
            let model = AppModel(
                api: PreviewAPIClient(),
                sessionStore: PreviewSessionStore(),
                passkeyService: PreviewPasskeyService(),
                signalService: PreviewCredentialSignalService()
            )
            model.state = state
            return model
        }
    }

    extension User {
        static let preview = User(
            id: UUID(),
            email: "user@example.com",
            userHandle: "dXNlci1oYW5kbGU",
            kind: .normal,
            recoveredAt: nil
        )
    }

    extension PasskeyCredential {
        static let previews = [
            PasskeyCredential(
                id: "credential-1",
                name: "iPhone",
                aaguid: nil,
                providerName: "iCloud キーチェーン",
                customName: nil,
                iconLight: nil,
                iconDark: nil,
                transports: ["internal", "hybrid"],
                backupEligible: true,
                backupState: true,
                alg: -7,
                createdAt: .now.addingTimeInterval(-86_400 * 30),
                lastUsedAt: .now.addingTimeInterval(-3_600)
            ),
            PasskeyCredential(
                id: "credential-2",
                name: nil,
                aaguid: nil,
                providerName: "セキュリティキー",
                customName: nil,
                iconLight: nil,
                iconDark: nil,
                transports: ["usb"],
                backupEligible: false,
                backupState: false,
                alg: -7,
                createdAt: .now.addingTimeInterval(-86_400 * 7),
                lastUsedAt: nil
            ),
        ]
    }

    extension UserSession {
        init(id: UUID, deviceLabel: String, createdAt: Date, lastSeenAt: Date, current: Bool) {
            self.id = id
            self.deviceLabel = deviceLabel
            self.createdAt = createdAt
            self.lastSeenAt = lastSeenAt
            self.current = current
        }

        static let previews = [
            UserSession(
                id: UUID(), deviceLabel: "iPhone", createdAt: .now.addingTimeInterval(-86_400),
                lastSeenAt: .now, current: true),
            UserSession(
                id: UUID(), deviceLabel: "Mac (Safari)",
                createdAt: .now.addingTimeInterval(-86_400 * 10),
                lastSeenAt: .now.addingTimeInterval(-7_200), current: false),
        ]
    }
#endif
