#if DEBUG
    import Foundation
    import Synchronization

    /// UI テスト用の Passkey API サーバー。状態を持ち、画面をまたぐ操作を最後まで通せる。
    /// 確認コードは常に `123456`。
    nonisolated final class FakePasskeyBackend: Sendable {
        static let baseURL = URL(string: "https://ui-test.invalid/api/v1")!
        static let initialToken = "initial-token"
        static let verificationCode = "123456"

        fileprivate static let current = Mutex<FakePasskeyBackend?>(nil)

        private struct Passkey {
            var id: String
            var name: String
            var createdAt: Date
        }

        private struct Flow {
            var id: UUID
            var email: String
            var purpose: String
            var status = "pending"
        }

        private struct State {
            var email: String?
            var kind = "normal"
            var passkeys: [Passkey] = []
            /// 有効なセッショントークンと、そのセッションが回復用か
            var tokens: [String: String] = [:]
            var otherSessionCount = 0
            var flows: [UUID: Flow] = [:]
            /// メールで本人確認を済ませたセッションのトークン
            var reauthenticatedTokens: Set<String> = []
        }

        private let state: Mutex<State>

        init(account: UITestScenario.Account) {
            var state = State()
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            switch account {
            case .none:
                break
            case .registered, .signedIn:
                state.email = "user@example.com"
                state.passkeys = [
                    Passkey(id: "a2V5LTE", name: "iCloud キーチェーン", createdAt: now),
                    Passkey(id: "a2V5LTI", name: "YubiKey", createdAt: now),
                ]
            case .signedInWithOnePasskey:
                state.email = "user@example.com"
                state.passkeys = [Passkey(id: "a2V5LTE", name: "iCloud キーチェーン", createdAt: now)]
            }
            if account == .signedIn || account == .signedInWithOnePasskey {
                state.tokens[Self.initialToken] = "normal"
                state.otherSessionCount = 1
            }
            self.state = Mutex(state)
            Self.current.withLock { $0 = self }
        }

        var session: URLSession {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [FakePasskeyBackendProtocol.self]
            return URLSession(configuration: configuration)
        }

        fileprivate func handle(_ request: URLRequest, body: Data?) -> (Int, Any?) {
            let method = request.httpMethod ?? "GET"
            let path = (request.url?.path ?? "").replacingOccurrences(of: "/api/v1", with: "")
            let json = body.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
            let token = request.value(forHTTPHeaderField: "Authorization")?
                .replacingOccurrences(of: "Bearer ", with: "")
            let flowSecret = request.value(forHTTPHeaderField: "X-Flow-Secret")
            var components = path.split(separator: "/").map(String.init)
            let id = components.count > 1 ? components[1] : ""
            if components.count > 1, !["options", "current", "revoke-others"].contains(id) {
                components[1] = "{id}"
            }
            let route = "\(method) /" + components.joined(separator: "/")

            return state.withLock { state in
                let sessionKind = token.flatMap { state.tokens[$0] }

                switch route {
                case "POST /email-verifications":
                    let purpose = json["purpose"] as? String ?? "signup"
                    if purpose == "reauthentication" {
                        guard sessionKind == "normal", let email = state.email else {
                            return Self.error(401, "unauthenticated")
                        }
                        let flow = Flow(id: UUID(), email: email, purpose: purpose)
                        state.flows[flow.id] = flow
                        return (202, ["id": flow.id.uuidString, "status": "pending", "secret": flow.id.uuidString])
                    }
                    if purpose == "email_change", !Self.isReauthenticated(state, token) {
                        return Self.reauthenticationRequired
                    }
                    let flow = Flow(
                        id: UUID(), email: json["email"] as? String ?? "",
                        purpose: json["purpose"] as? String ?? "signup")
                    state.flows[flow.id] = flow
                    return (202, ["id": flow.id.uuidString, "status": "pending", "secret": flow.id.uuidString])

                case "GET /email-verifications/{id}":
                    guard let flow = UUID(uuidString: id).flatMap({ state.flows[$0] }) else {
                        return Self.error(404, "not_found")
                    }
                    return (200, ["id": id, "status": flow.status])

                case "POST /email-verifications/{id}/verify":
                    guard let flowID = UUID(uuidString: id), var flow = state.flows[flowID] else {
                        return Self.error(404, "not_found")
                    }
                    guard json["code"] as? String == Self.verificationCode else {
                        return Self.error(400, "invalid_code", "コードが正しくありません")
                    }
                    flow.status = "verified"
                    state.flows[flowID] = flow
                    switch flow.purpose {
                    case "recovery":
                        guard state.email == flow.email else {
                            return Self.error(400, "invalid_code", "コードが正しくありません")
                        }
                        let newToken = UUID().uuidString
                        state.tokens[newToken] = "recovery"
                        state.kind = "recovery"
                        return (200, ["status": "verified", "kind": "recovery", "token": newToken])
                    case "email_change":
                        guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                        state.email = flow.email
                        let newToken = UUID().uuidString
                        state.tokens[newToken] = "normal"
                        return (200, ["status": "verified", "token": newToken, "email": flow.email])
                    case "reauthentication":
                        guard sessionKind == "normal" else { return Self.error(401, "unauthenticated") }
                        if let token { state.tokens[token] = nil }
                        let newToken = UUID().uuidString
                        state.tokens[newToken] = "normal"
                        state.reauthenticatedTokens.insert(newToken)
                        state.flows[flowID] = nil
                        return (200, ["status": "verified", "kind": "normal", "token": newToken])
                    default:
                        return (200, ["status": "verified"])
                    }

                case "POST /registrations/options":
                    guard flowSecret != nil || sessionKind != nil else {
                        return Self.error(401, "unauthenticated")
                    }
                    if flowSecret == nil, sessionKind == "normal", !Self.isReauthenticated(state, token) {
                        return Self.reauthenticationRequired
                    }
                    let email = state.email ?? "new@example.com"
                    return (200, [
                        "challenge": "AAEC",
                        "rp": ["id": "passkey.kantacky.com", "name": "Passkey"],
                        "user": ["id": "AAEC", "name": email, "displayName": email],
                        "pubKeyCredParams": [["type": "public-key", "alg": -7]],
                        "attestation": "none",
                        "excludeCredentials": [],
                    ])

                case "POST /registrations":
                    let passkey = Passkey(
                        id: json["id"] as? String ?? UUID().uuidString,
                        name: "新しいパスキー", createdAt: Date())
                    var response: [String: Any] = [:]
                    if let flowSecret, let flowID = UUID(uuidString: flowSecret),
                        let flow = state.flows[flowID]
                    {
                        guard state.email != flow.email else {
                            return Self.error(409, "email_taken")
                        }
                        state.email = flow.email
                        state.passkeys = [passkey]
                        state.flows[flowID] = nil
                        let newToken = UUID().uuidString
                        state.tokens[newToken] = "normal"
                        response["token"] = newToken
                    } else if sessionKind == "recovery" {
                        state.passkeys.append(passkey)
                        state.kind = "normal"
                        state.tokens = [:]
                        state.otherSessionCount = 0
                        let newToken = UUID().uuidString
                        state.tokens[newToken] = "normal"
                        response["token"] = newToken
                    } else if sessionKind == "normal" {
                        guard Self.isReauthenticated(state, token) else {
                            return Self.reauthenticationRequired
                        }
                        state.passkeys.append(passkey)
                    } else {
                        return Self.error(401, "unauthenticated")
                    }
                    response["user"] = Self.user(state)
                    response["passkey"] = Self.passkeyJSON(passkey)
                    return (200, response)

                case "POST /authentications/options":
                    return (200, ["challenge": "AAEC", "rpId": "passkey.kantacky.com"])

                case "POST /authentications":
                    guard state.email != nil, !state.passkeys.isEmpty else {
                        return Self.error(
                            400, "unknown_credential", "このパスキーは登録されていません")
                    }
                    let newToken = UUID().uuidString
                    state.tokens[newToken] = "normal"
                    return (200, ["user": Self.user(state), "token": newToken])

                case "GET /me":
                    guard sessionKind != nil, state.email != nil else {
                        return Self.error(401, "unauthenticated")
                    }
                    var me = Self.user(state)
                    me["kind"] = sessionKind
                    return (200, me)

                case "DELETE /me":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    guard Self.isReauthenticated(state, token) else {
                        return Self.reauthenticationRequired
                    }
                    state = State()
                    return (204, nil)

                case "GET /passkeys":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    return (200, ["passkeys": state.passkeys.map(Self.passkeyJSON)])

                case "PATCH /passkeys/{id}":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    guard let index = state.passkeys.firstIndex(where: { $0.id == id }) else {
                        return Self.error(404, "not_found")
                    }
                    if let name = json["name"] as? String { state.passkeys[index].name = name }
                    return (200, Self.passkeyJSON(state.passkeys[index]))

                case "DELETE /passkeys/{id}":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    guard state.passkeys.count > 1 else {
                        return Self.error(409, "last_passkey")
                    }
                    state.passkeys.removeAll { $0.id == id }
                    return (200, ["allAcceptedCredentialIds": state.passkeys.map(\.id)])

                case "GET /sessions":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    var sessions = [Self.sessionJSON(id: Self.currentSessionID, label: "iPhone", current: true)]
                    if state.otherSessionCount > 0 {
                        sessions.append(Self.sessionJSON(id: Self.otherSessionID, label: "Mac", current: false))
                    }
                    return (200, ["sessions": sessions])

                case "DELETE /sessions/current":
                    if let token { state.tokens[token] = nil }
                    return (204, nil)

                case "DELETE /sessions/{id}", "POST /sessions/revoke-others":
                    guard sessionKind != nil else { return Self.error(401, "unauthenticated") }
                    state.otherSessionCount = 0
                    return (204, nil)

                default:
                    return Self.error(404, "not_found")
                }
            }
        }

        private static let currentSessionID = "22222222-2222-2222-2222-222222222222"
        private static let otherSessionID = "55555555-5555-5555-5555-555555555555"

        private static var reauthenticationRequired: (Int, Any?) {
            error(403, "reauthentication_required", "続行するには本人確認が必要です")
        }

        private static func isReauthenticated(_ state: State, _ token: String?) -> Bool {
            token.map { state.reauthenticatedTokens.contains($0) } ?? false
        }

        private static func error(_ status: Int, _ code: String, _ message: String = "エラーが発生しました")
            -> (Int, Any?)
        {
            (status, ["error": ["code": code, "message": message]])
        }

        private static func user(_ state: State) -> [String: Any] {
            [
                "id": "33333333-3333-3333-3333-333333333333",
                "email": state.email ?? "",
                "userHandle": "AAEC",
            ]
        }

        private static func passkeyJSON(_ passkey: Passkey) -> [String: Any] {
            [
                "id": passkey.id,
                "name": passkey.name,
                "createdAt": passkey.createdAt.formatted(.iso8601),
                "backupEligible": true,
                "backupState": true,
                "alg": -7,
                "transports": ["internal"],
            ]
        }

        private static func sessionJSON(id: String, label: String, current: Bool) -> [String: Any] {
            let date = Date(timeIntervalSince1970: 1_800_000_000).formatted(.iso8601)
            return [
                "id": id, "deviceLabel": label, "createdAt": date, "lastSeenAt": date,
                "isCurrent": current,
            ]
        }
    }

    private nonisolated final class FakePasskeyBackendProtocol: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let url = request.url,
                let backend = FakePasskeyBackend.current.withLock({ $0 })
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                return
            }
            let (status, body) = backend.handle(request, body: Self.body(of: request))
            let data = body.flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data()
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: data.isEmpty ? [:] : ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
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
#endif
