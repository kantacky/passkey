import Dependencies
import DependenciesMacros
import Foundation
import PasskeyClient
import Synchronization

/// Passkey API との連携
@DependencyClient
nonisolated struct PasskeyAPIGateway: Sendable {
    var startEmailVerification:
        @Sendable (_ email: String, _ purpose: VerificationPurpose) async throws
            -> EmailVerificationFlow
    var emailVerificationStatus:
        @Sendable (_ flow: EmailVerificationFlow) async throws -> VerificationStatus
    var verifyEmail:
        @Sendable (
            _ flow: EmailVerificationFlow, _ request: VerifyEmailRequest, _ includeSession: Bool
        ) async throws -> EmailVerificationResult
    var registrationOptions:
        @Sendable (_ flowSecret: String?) async throws -> RegistrationOptions
    var register:
        @Sendable (_ credential: RegistrationFinishRequest, _ flowSecret: String?) async throws
            -> RegistrationFinishResponse
    var authenticationOptions: @Sendable (_ reauth: Bool) async throws -> AuthenticationOptions
    /// アサーションを検証し、発行されたセッショントークンを返す
    var authenticate: @Sendable (_ assertion: AssertionFinishRequest) async throws -> String
    var me: @Sendable () async throws -> User
    var passkeys: @Sendable () async throws -> [PasskeyCredential]
    var renamePasskey:
        @Sendable (_ id: String, _ name: String?) async throws -> PasskeyCredential
    /// パスキーを削除し、残っているパスキーの ID を返す
    var deletePasskey: @Sendable (_ id: String) async throws -> [String]
    var sessions: @Sendable () async throws -> [UserSession]
    var signOut: @Sendable () async throws -> Void
    var revokeSession: @Sendable (_ id: UUID) async throws -> Void
    var revokeOtherSessions: @Sendable () async throws -> Void
    var deleteAccount: @Sendable (_ email: String) async throws -> Void
    /// API がセッション切れを返すたびに値を流す
    var sessionExpirations: @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }
}

nonisolated extension PasskeyAPIGateway: DependencyKey {
    static let liveValue: PasskeyAPIGateway = {
        let impl = PasskeyAPIGatewayImpl()
        return PasskeyAPIGateway(
            startEmailVerification: impl.startEmailVerification,
            emailVerificationStatus: impl.emailVerificationStatus,
            verifyEmail: impl.verifyEmail,
            registrationOptions: impl.registrationOptions,
            register: impl.register,
            authenticationOptions: impl.authenticationOptions,
            authenticate: impl.authenticate,
            me: impl.me,
            passkeys: impl.passkeys,
            renamePasskey: impl.renamePasskey,
            deletePasskey: impl.deletePasskey,
            sessions: impl.sessions,
            signOut: impl.signOut,
            revokeSession: impl.revokeSession,
            revokeOtherSessions: impl.revokeOtherSessions,
            deleteAccount: impl.deleteAccount,
            sessionExpirations: impl.sessionExpirations
        )
    }()
}

nonisolated extension DependencyValues {
    var passkeyAPIGateway: PasskeyAPIGateway {
        get { self[PasskeyAPIGateway.self] }
        set { self[PasskeyAPIGateway.self] = newValue }
    }
}

private nonisolated struct PasskeyAPIGatewayImpl: Sendable {
    /// メール確認フローの有効期限 (サーバーと同じ 10 分)
    private static let flowLifetime: TimeInterval = 600

    @Dependency(\.passkeyAPIClient) private var passkeyAPIClient
    @Dependency(\.sessionRepository) private var sessionRepository
    @Dependency(\.date.now) private var now
    @Dependency(\.sessionExpirationBroadcaster) private var sessionExpirationBroadcaster

    func startEmailVerification(email: String, purpose: VerificationPurpose) async throws
        -> EmailVerificationFlow
    {
        let output = try await perform {
            try await $0.startEmailVerification(
                body: .json(.init(email: email, purpose: .init(purpose))))
        }
        switch output {
        case .accepted(let response):
            let body = try response.body.json
            guard let id = UUID(uuidString: body.id), let secret = body.secret else {
                throw APIError.invalidResponse
            }
            return EmailVerificationFlow(
                id: id, secret: secret, expiresAt: now.addingTimeInterval(Self.flowLifetime))
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func emailVerificationStatus(flow: EmailVerificationFlow) async throws -> VerificationStatus {
        let output = try await perform(flowSecret: flow.secret) {
            try await $0.getEmailVerification(path: .init(id: flow.id.uuidString))
        }
        switch output {
        case .ok(let response):
            return VerificationStatus(try response.body.json.status)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func verifyEmail(
        flow: EmailVerificationFlow, request: VerifyEmailRequest, includeSession: Bool
    ) async throws -> EmailVerificationResult {
        let output = try await perform(flowSecret: flow.secret, includeSession: includeSession) {
            try await $0.verifyEmail(
                path: .init(id: flow.id.uuidString),
                body: .json(.init(token: request.token, code: request.code)))
        }
        switch output {
        case .ok(let response):
            let body = try response.body.json
            return EmailVerificationResult(sessionToken: body.token, email: body.email)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func registrationOptions(flowSecret: String?) async throws -> RegistrationOptions {
        let output = try await perform(flowSecret: flowSecret, includeSession: flowSecret == nil) {
            try await $0.getRegistrationOptions()
        }
        switch output {
        case .ok(let response):
            return RegistrationOptions(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func register(credential: RegistrationFinishRequest, flowSecret: String?) async throws
        -> RegistrationFinishResponse
    {
        let output = try await perform(flowSecret: flowSecret, includeSession: flowSecret == nil) {
            try await $0.register(body: .json(.init(credential)))
        }
        switch output {
        case .ok(let response):
            let body = try response.body.json
            return RegistrationFinishResponse(
                sessionToken: body.token, passkey: PasskeyCredential(body.passkey))
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func authenticationOptions(reauth: Bool) async throws -> AuthenticationOptions {
        let output = try await perform {
            try await $0.getAuthenticationOptions(body: .json(.init(reauth: reauth)))
        }
        switch output {
        case .ok(let response):
            return AuthenticationOptions(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func authenticate(assertion: AssertionFinishRequest) async throws -> String {
        let output = try await perform {
            try await $0.authenticate(body: .json(.init(assertion)))
        }
        switch output {
        case .ok(let response):
            guard let token = try response.body.json.token else {
                throw APIError.missingSessionToken
            }
            return token
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func me() async throws -> User {
        switch try await perform({ try await $0.getMe() }) {
        case .ok(let response):
            return try User(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func passkeys() async throws -> [PasskeyCredential] {
        switch try await perform({ try await $0.listPasskeys() }) {
        case .ok(let response):
            return try response.body.json.passkeys.map(PasskeyCredential.init)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func renamePasskey(id: String, name: String?) async throws -> PasskeyCredential {
        let output = try await perform {
            try await $0.renamePasskey(path: .init(id: id), body: .json(.init(name: name)))
        }
        switch output {
        case .ok(let response):
            return PasskeyCredential(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func deletePasskey(id: String) async throws -> [String] {
        switch try await perform({ try await $0.deletePasskey(path: .init(id: id)) }) {
        case .ok(let response):
            return try response.body.json.allAcceptedCredentialIds
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func sessions() async throws -> [UserSession] {
        switch try await perform({ try await $0.listSessions() }) {
        case .ok(let response):
            return try response.body.json.sessions.map(UserSession.init)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func signOut() async throws {
        switch try await perform({ try await $0.signOut() }) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func revokeSession(id: UUID) async throws {
        switch try await perform({ try await $0.revokeSession(path: .init(id: id.uuidString)) }) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func revokeOtherSessions() async throws {
        switch try await perform({ try await $0.revokeOtherSessions() }) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func deleteAccount(email: String) async throws {
        switch try await perform({ try await $0.deleteMe(body: .json(.init(email: email))) }) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func sessionExpirations() -> AsyncStream<Void> {
        sessionExpirationBroadcaster.stream()
    }

    /// セッション・フローの認証情報を付けて API を呼ぶ
    private func perform<Output>(
        flowSecret: String? = nil,
        includeSession: Bool = true,
        _ operation: (any APIProtocol) async throws -> Output
    ) async throws -> Output {
        let api = try passkeyAPIClient.api()
        let context = PasskeyAPIRequestContext(
            sessionToken: includeSession ? sessionRepository.get() : nil,
            flowSecret: flowSecret
        )
        return try await PasskeyAPIRequestContext.$current.withValue(context) {
            try await operation(api)
        }
    }

    private func failure(_ statusCode: Int, _ response: Components.Responses._Error) -> APIError {
        let detail = try? response.body.json.error
        let error = APIError.httpStatus(
            statusCode, code: detail?.code, message: detail?.message,
            retryAfter: response.headers.retryAfter)
        if error.isUnauthenticated {
            sessionExpirationBroadcaster.send()
        }
        return error
    }
}

/// セッション切れを購読者全員に伝える
nonisolated final class SessionExpirationBroadcaster: Sendable {
    private let continuations = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

    func stream() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let id = UUID()
        continuations.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            _ = self?.continuations.withLock { $0.removeValue(forKey: id) }
        }
        return stream
    }

    func send() {
        for continuation in continuations.withLock({ Array($0.values) }) {
            continuation.yield()
        }
    }
}

nonisolated extension SessionExpirationBroadcaster: DependencyKey {
    static let liveValue = SessionExpirationBroadcaster()
}

nonisolated extension DependencyValues {
    var sessionExpirationBroadcaster: SessionExpirationBroadcaster {
        get { self[SessionExpirationBroadcaster.self] }
        set { self[SessionExpirationBroadcaster.self] = newValue }
    }
}
