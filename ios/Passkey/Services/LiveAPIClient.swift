import Foundation
import HTTPTypes
import OpenAPIRuntime
import OpenAPIURLSession
import PasskeyClient
import UIKit

actor LiveAPIClient: APIClient {
    private let client: Client

    // UIDevice は MainActor 分離のため、User-Agent は生成時に MainActor 上で一度だけ組み立てる。
    @MainActor
    init(
        baseURL: URL? = nil,
        urlSession: URLSession? = nil,
        sessionStore: any SessionStore
    ) {
        let serverURL: URL
        if let baseURL {
            serverURL = baseURL
        } else if let configured = ProcessInfo.processInfo.environment["PASSKEY_API_BASE_URL"],
            let url = URL(string: configured)
        {
            serverURL = url
        } else {
            serverURL = PasskeyConfiguration.defaultAPIBaseURL
        }
        let session: URLSession
        if let urlSession {
            session = urlSession
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            session = URLSession(configuration: configuration)
        }
        let version =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.0"
        let device = UIDevice.current
        let userAgent = "Passkey-iOS/\(version) (\(device.model); iOS \(device.systemVersion))"
        client = Client(
            serverURL: serverURL,
            configuration: Configuration(dateTranscoder: FlexibleISO8601DateTranscoder()),
            transport: URLSessionTransport(configuration: .init(session: session)),
            middlewares: [
                CredentialMiddleware(sessionStore: sessionStore, userAgent: userAgent)
            ]
        )
    }

    func startEmailVerification(email: String, purpose: VerificationPurpose) async throws
        -> EmailVerificationStartResponse
    {
        let output = try await client.startEmailVerification(
            body: .json(.init(email: email, purpose: .init(purpose))))
        switch output {
        case .accepted(let response):
            let body = try response.body.json
            guard let id = UUID(uuidString: body.id), let secret = body.secret else {
                throw APIError.invalidResponse
            }
            return EmailVerificationStartResponse(id: id, secret: secret, expiresAt: nil)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func emailVerificationStatus(id: UUID, secret: String) async throws
        -> EmailVerificationStatusResponse
    {
        let output = try await RequestContext.$current.withValue(.init(flowSecret: secret)) {
            try await client.getEmailVerification(path: .init(id: id.uuidString))
        }
        switch output {
        case .ok(let response):
            return EmailVerificationStatusResponse(status: .init(try response.body.json.status))
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func verifyEmail(id: UUID, secret: String, request: VerifyEmailRequest, includeSession: Bool)
        async throws -> VerifyEmailResponse
    {
        let context = RequestContext(flowSecret: secret, includeSession: includeSession)
        let output = try await RequestContext.$current.withValue(context) {
            try await client.verifyEmail(
                path: .init(id: id.uuidString),
                body: .json(.init(token: request.token, code: request.code)))
        }
        switch output {
        case .ok(let response):
            let body = try response.body.json
            return VerifyEmailResponse(
                status: .verified,
                session: body.token.map(SessionResponse.init(token:)),
                email: body.email)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func registrationOptions(flowSecret: String?) async throws -> RegistrationOptions {
        let context = RequestContext(flowSecret: flowSecret, includeSession: flowSecret == nil)
        let output = try await RequestContext.$current.withValue(context) {
            try await client.getRegistrationOptions()
        }
        switch output {
        case .ok(let response):
            return RegistrationOptions(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func register(_ request: RegistrationFinishRequest, flowSecret: String?) async throws
        -> RegistrationFinishResponse
    {
        let context = RequestContext(flowSecret: flowSecret, includeSession: flowSecret == nil)
        let output = try await RequestContext.$current.withValue(context) {
            try await client.register(body: .json(.init(request)))
        }
        switch output {
        case .ok(let response):
            let body = try response.body.json
            return RegistrationFinishResponse(
                token: body.token, passkey: PasskeyCredential(body.passkey))
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func authenticationOptions(reauth: Bool) async throws -> AuthenticationOptions {
        let output = try await client.getAuthenticationOptions(
            body: .json(.init(reauth: reauth)))
        switch output {
        case .ok(let response):
            return AuthenticationOptions(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func authenticate(_ request: AssertionFinishRequest) async throws -> SessionResponse {
        let output = try await client.authenticate(body: .json(.init(request)))
        switch output {
        case .ok(let response):
            guard let token = try response.body.json.token else {
                throw APIError.missingSessionToken
            }
            return SessionResponse(token: token)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func me() async throws -> User {
        switch try await client.getMe() {
        case .ok(let response):
            return try User(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func passkeys() async throws -> [PasskeyCredential] {
        switch try await client.listPasskeys() {
        case .ok(let response):
            return try response.body.json.passkeys.map(PasskeyCredential.init)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func renamePasskey(id: String, name: String?) async throws -> PasskeyCredential {
        let output = try await client.renamePasskey(
            path: .init(id: id), body: .json(.init(name: name)))
        switch output {
        case .ok(let response):
            return PasskeyCredential(try response.body.json)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func deletePasskey(id: String) async throws -> DeletePasskeyResponse {
        switch try await client.deletePasskey(path: .init(id: id)) {
        case .ok(let response):
            return DeletePasskeyResponse(
                allAcceptedCredentialIds: try response.body.json.allAcceptedCredentialIds)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func sessions() async throws -> [UserSession] {
        switch try await client.listSessions() {
        case .ok(let response):
            return try response.body.json.sessions.map(UserSession.init)
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func signOut() async throws {
        switch try await client.signOut() {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func revokeSession(id: UUID) async throws {
        switch try await client.revokeSession(path: .init(id: id.uuidString)) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func revokeOtherSessions() async throws {
        switch try await client.revokeOtherSessions() {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    func deleteAccount(email: String) async throws {
        switch try await client.deleteMe(body: .json(.init(email: email))) {
        case .noContent:
            return
        case .default(let statusCode, let error):
            throw failure(statusCode, error)
        }
    }

    private func failure(_ statusCode: Int, _ response: Components.Responses._Error) -> APIError {
        let detail = try? response.body.json.error
        let error = APIError.httpStatus(
            statusCode, code: detail?.code, message: detail?.message,
            retryAfter: response.headers.retryAfter)
        if error.isUnauthenticated {
            NotificationCenter.default.post(name: .passkeySessionExpired, object: nil)
        }
        return error
    }
}

/// リクエストごとに変わる認証情報。ミドルウェアへ TaskLocal で渡す。
nonisolated struct RequestContext: Sendable {
    @TaskLocal static var current = RequestContext()

    var flowSecret: String?
    var includeSession = true
}

/// iOS クライアントの識別ヘッダーと、セッション・フローの認証情報を付ける。
nonisolated struct CredentialMiddleware: ClientMiddleware {
    let sessionStore: any SessionStore
    let userAgent: String

    @concurrent func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next:
            @concurrent @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (
                HTTPResponse, HTTPBody?
            )
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        let context = RequestContext.current
        request.headerFields[.init("X-Client")!] = "ios"
        request.headerFields[.userAgent] = userAgent
        if context.includeSession, let token = sessionStore.sessionToken() {
            request.headerFields[.authorization] = "Bearer \(token)"
        }
        if let flowSecret = context.flowSecret {
            request.headerFields[.init("X-Flow-Secret")!] = flowSecret
        }
        return try await next(request, body, baseURL)
    }
}

/// 小数秒の有無どちらの ISO 8601 も受け付ける。
nonisolated struct FlexibleISO8601DateTranscoder: DateTranscoder {
    func encode(_ date: Date) throws -> String {
        date.formatted(.iso8601)
    }

    func decode(_ string: String) throws -> Date {
        if let date = try? Date(
            string, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))
        {
            return date
        }
        if let date = try? Date(string, strategy: .iso8601) {
            return date
        }
        throw DecodingError.dataCorrupted(
            .init(codingPath: [], debugDescription: "Invalid ISO 8601 date: \(string)"))
    }
}
