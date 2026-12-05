import Dependencies
import DependenciesMacros
import Foundation
import HTTPTypes
import OpenAPIRuntime
import OpenAPIURLSession
import PasskeyClient
import UIKit

/// Passkey API の生成済みクライアントを提供する
@DependencyClient
nonisolated struct PasskeyAPIClient: Sendable {
    var api: @Sendable () throws -> any APIProtocol
}

nonisolated extension PasskeyAPIClient: DependencyKey {
    static let liveValue: PasskeyAPIClient = {
        let impl = PasskeyAPIClientImpl(serverURL: PasskeyAPIClientImpl.defaultServerURL)
        return PasskeyAPIClient(api: impl.api)
    }()

    static var testValue: PasskeyAPIClient { PasskeyAPIClient() }
    static var previewValue: PasskeyAPIClient { PasskeyAPIClient() }

    /// 接続先と URLSession を指定して生成する
    static func live(serverURL: URL, session: URLSession) -> PasskeyAPIClient {
        let impl = PasskeyAPIClientImpl(serverURL: serverURL, session: session)
        return PasskeyAPIClient(api: impl.api)
    }
}

nonisolated extension DependencyValues {
    var passkeyAPIClient: PasskeyAPIClient {
        get { self[PasskeyAPIClient.self] }
        set { self[PasskeyAPIClient.self] = newValue }
    }
}

/// リクエストごとに付ける認証情報。ミドルウェアへ TaskLocal で渡す。
nonisolated struct PasskeyAPIRequestContext: Sendable {
    @TaskLocal static var current = PasskeyAPIRequestContext()

    var sessionToken: String?
    var flowSecret: String?
}

private nonisolated struct PasskeyAPIClientImpl: Sendable {
    static var defaultServerURL: URL {
        if let configured = ProcessInfo.processInfo.environment["PASSKEY_API_BASE_URL"],
            let url = URL(string: configured)
        {
            return url
        }
        return URL(string: "https://passkey.kantacky.com/api/v1")!
    }

    private let client: Client

    init(serverURL: URL, session: URLSession = Self.makeSession()) {
        client = Client(
            serverURL: serverURL,
            configuration: Configuration(dateTranscoder: FlexibleISO8601DateTranscoder()),
            transport: URLSessionTransport(configuration: .init(session: session)),
            middlewares: [CredentialMiddleware()]
        )
    }

    func api() -> any APIProtocol {
        client
    }

    private static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }
}

/// iOS クライアントの識別ヘッダーと、セッション・フローの認証情報を付ける。
private nonisolated struct CredentialMiddleware: ClientMiddleware {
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
        let context = PasskeyAPIRequestContext.current
        request.headerFields[.init("X-Client")!] = "ios"
        request.headerFields[.userAgent] = await Self.userAgent()
        if let sessionToken = context.sessionToken {
            request.headerFields[.authorization] = "Bearer \(sessionToken)"
        }
        if let flowSecret = context.flowSecret {
            request.headerFields[.init("X-Flow-Secret")!] = flowSecret
        }
        return try await next(request, body, baseURL)
    }

    // UIDevice は MainActor 分離のため、MainActor 上で組み立てる。
    @MainActor
    private static func userAgent() -> String {
        let version =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "1.0"
        let device = UIDevice.current
        return "Passkey-iOS/\(version) (\(device.model); iOS \(device.systemVersion))"
    }
}

/// 小数秒の有無どちらの ISO 8601 も受け付ける。
private nonisolated struct FlexibleISO8601DateTranscoder: DateTranscoder {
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
