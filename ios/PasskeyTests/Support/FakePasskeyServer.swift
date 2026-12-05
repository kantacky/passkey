import Foundation
import Synchronization

/// Passkey API サーバーのフェイク。プロセス外の依存なので、HTTP の境界で差し替える。
nonisolated final class FakePasskeyServer: Sendable {
    struct Response: Sendable {
        var status: Int
        var body: String
        var headers: [String: String] = [:]
    }

    struct Request: Sendable {
        let urlRequest: URLRequest
        let body: Data?

        var method: String { urlRequest.httpMethod ?? "GET" }

        func header(_ name: String) -> String? {
            urlRequest.value(forHTTPHeaderField: name)
        }

        var json: [String: Any]? {
            body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
    }

    private struct State {
        var routes: [String: [Response]] = [:]
        var requests: [(route: String, request: Request)] = []
    }

    private static let registry = Mutex<[String: FakePasskeyServer]>([:])

    let host = "\(UUID().uuidString.lowercased()).test"
    private let state = Mutex(State())

    init() {
        Self.registry.withLock { $0[host] = self }
    }

    var baseURL: URL { URL(string: "https://\(host)/api/v1")! }

    var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// 応答を登録する。複数渡すと順に返し、最後の応答を返し続ける。
    func stub(_ method: String, _ path: String, _ responses: Response...) {
        state.withLock { $0.routes["\(method) \(path)"] = responses }
    }

    func stub(_ method: String, _ path: String, status: Int = 200, json: String) {
        stub(method, path, Response(status: status, body: json))
    }

    /// API のエラー応答を登録する
    func stubError(
        _ method: String, _ path: String, status: Int, code: String,
        message: String = "エラー", retryAfter: Int? = nil
    ) {
        stub(method, path, .error(status: status, code: code, message: message, retryAfter: retryAfter))
    }

    func requests(_ method: String, _ path: String) -> [Request] {
        state.withLock { state in
            state.requests.filter { $0.route == "\(method) \(path)" }.map(\.request)
        }
    }

    var allRequests: [Request] {
        state.withLock { $0.requests.map(\.request) }
    }

    fileprivate static func server(for host: String?) -> FakePasskeyServer? {
        guard let host else { return nil }
        return registry.withLock { $0[host] }
    }

    fileprivate func handle(_ request: Request) -> Response {
        let path = request.urlRequest.url?.path ?? ""
        let route = "\(request.method) \(path.replacingOccurrences(of: "/api/v1", with: ""))"
        return state.withLock { state in
            state.requests.append((route, request))
            guard var responses = state.routes[route], let first = responses.first else {
                return .error(status: 404, code: "not_found", message: "\(route) は未登録です")
            }
            if responses.count > 1 {
                responses.removeFirst()
                state.routes[route] = responses
            }
            return first
        }
    }
}

nonisolated extension FakePasskeyServer.Response {
    static func json(_ body: String, status: Int = 200) -> Self {
        Self(status: status, body: body)
    }

    static let noContent = Self(status: 204, body: "")

    static func error(status: Int, code: String, message: String = "エラー", retryAfter: Int? = nil)
        -> Self
    {
        var headers: [String: String] = [:]
        if let retryAfter { headers["Retry-After"] = String(retryAfter) }
        return Self(
            status: status,
            body: #"{"error":{"code":"\#(code)","message":"\#(message)"}}"#,
            headers: headers
        )
    }
}

private nonisolated final class FakeURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let server = FakePasskeyServer.server(for: url.host) else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        let response = server.handle(.init(urlRequest: request, body: Self.body(of: request)))
        var headers = response.headers
        if !response.body.isEmpty { headers["Content-Type"] = "application/json" }
        let httpResponse = HTTPURLResponse(
            url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: httpResponse, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
