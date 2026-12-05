import Dependencies
import Foundation
import Testing

@testable import Passkey

@Suite("PasskeyAPIGateway")
@MainActor
struct PasskeyAPIGatewayTests {
    @Test("iOS クライアントの識別ヘッダーとセッションの Bearer トークンを付ける")
    func sendsClientHeadersAndBearer() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/me", json: Fixture.me())

        _ = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.me()
        }

        let request = try #require(env.server.requests("GET", "/me").first)
        #expect(request.header("X-Client") == "ios")
        #expect(request.header("Authorization") == "Bearer old-token")
        #expect(request.header("User-Agent")?.hasPrefix("Passkey-iOS/") == true)
    }

    @Test("セッションがなければ Authorization ヘッダーを付けない")
    func omitsAuthorizationWithoutSession() async throws {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications/options", json: Fixture.authenticationOptions)

        _ = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.authenticationOptions(false)
        }

        let request = try #require(env.server.requests("POST", "/authentications/options").first)
        #expect(request.header("Authorization") == nil)
        #expect(request.json?["reauth"] as? Bool == false)
    }

    @Test("フローの確認状態の取得ではフローのシークレットを付ける")
    func sendsFlowSecret() async throws {
        let env = TestEnvironment()
        env.server.stub(
            "GET", "/email-verifications/\(Fixture.flowID.uuidString)",
            json: Fixture.flowStatus("verified"))

        let status = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.emailVerificationStatus(Fixture.flow)
        }

        #expect(status == .verified)
        let request = try #require(env.server.allRequests.first)
        #expect(request.header("X-Flow-Secret") == "flow-secret")
    }

    @Test("セッションを含めない確認ではサインイン済みでも Bearer トークンを付けない")
    func verifyEmailWithoutSession() async throws {
        let env = TestEnvironment.signedIn()
        let path = "/email-verifications/\(Fixture.flowID.uuidString)/verify"
        env.server.stub("POST", path, json: Fixture.verifyEmail(token: nil))

        let result = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.verifyEmail(Fixture.flow, .code("123456"), false)
        }

        #expect(result == EmailVerificationResult(sessionToken: nil, email: nil))
        let request = try #require(env.server.requests("POST", path).first)
        #expect(request.header("Authorization") == nil)
        #expect(request.header("X-Flow-Secret") == "flow-secret")
        #expect(request.json?["code"] as? String == "123456")
    }

    @Test("フローのシークレットでパスキーを登録するときはセッションを付けない")
    func registrationWithFlowSecret() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)

        let options = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.registrationOptions("flow-secret")
        }

        #expect(options.rp.id == "passkey.kantacky.com")
        #expect(options.excludeCredentials?.map(\.id) == ["ZXhpc3Q"])
        let request = try #require(env.server.allRequests.first)
        #expect(request.header("Authorization") == nil)
        #expect(request.header("X-Flow-Secret") == "flow-secret")
    }

    @Test("フローのシークレットがなければセッションでパスキーを登録する")
    func registrationWithSession() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("POST", "/registrations/options", json: Fixture.registrationOptions)

        _ = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.registrationOptions(nil)
        }

        let request = try #require(env.server.allRequests.first)
        #expect(request.header("Authorization") == "Bearer old-token")
        #expect(request.header("X-Flow-Secret") == nil)
    }

    @Test("確認メールの送信では目的を送り、有効期限 10 分のフローを返す")
    func startEmailVerification() async throws {
        let env = TestEnvironment()
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification())

        let flow = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.startEmailVerification("new@example.com", .emailChange)
        }

        #expect(
            flow
                == EmailVerificationFlow(
                    id: Fixture.flowID, secret: "flow-secret",
                    expiresAt: TestEnvironment.now.addingTimeInterval(600)))
        let request = try #require(env.server.allRequests.first)
        #expect(request.json?["email"] as? String == "new@example.com")
        #expect(request.json?["purpose"] as? String == "email_change")
    }

    @Test("確認メールの応答にシークレットがなければ不正な応答とする")
    func startEmailVerificationWithoutSecret() async {
        let env = TestEnvironment()
        env.server.stub(
            "POST", "/email-verifications", status: 202,
            json: Fixture.startEmailVerification(secret: nil))

        await #expect(throws: APIError.invalidResponse) {
            try await env.run {
                @Dependency(\.passkeyAPIGateway) var gateway
                _ = try await gateway.startEmailVerification("a@example.com", .signup)
            }
        }
    }

    @Test("エラー応答のコード・メッセージ・Retry-After を APIError にする")
    func decodesErrorResponse() async {
        let env = TestEnvironment.signedIn()
        env.server.stubError(
            "GET", "/passkeys", status: 429, code: "rate_limited", message: "待ってください",
            retryAfter: 30)

        await #expect(
            throws: APIError.httpStatus(
                429, code: "rate_limited", message: "待ってください", retryAfter: 30)
        ) {
            try await env.run {
                @Dependency(\.passkeyAPIGateway) var gateway
                _ = try await gateway.passkeys()
            }
        }
    }

    @Test("セッション切れの応答を受けると購読者に通知する")
    func broadcastsSessionExpiration() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stubError("GET", "/sessions", status: 401, code: "unauthenticated")

        try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            var expirations = gateway.sessionExpirations().makeAsyncIterator()
            _ = try? await gateway.sessions()
            let received: Void? = await expirations.next()
            #expect(received != nil)
        }
    }

    @Test("認証の応答にトークンがなければ missingSessionToken を投げる")
    func authenticateWithoutToken() async {
        let env = TestEnvironment()
        env.server.stub("POST", "/authentications", json: Fixture.authentication(token: nil))

        await #expect(throws: APIError.missingSessionToken) {
            try await env.run {
                @Dependency(\.passkeyAPIGateway) var gateway
                _ = try await gateway.authenticate(
                    AssertionFinishRequest(
                        id: "a", rawId: "a", type: "public-key",
                        response: .init(
                            clientDataJSON: "", authenticatorData: "", signature: "",
                            userHandle: "")))
            }
        }
    }

    @Test("回復セッションのユーザー情報と回復日時を変換する")
    func meConversion() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "GET", "/me",
            json:
                #"{"id":"\#(Fixture.userID)","email":"user@example.com","userHandle":"AAEC","kind":"recovery","recoveredAt":"2027-01-15T09:00:00.123Z"}"#
        )

        let user = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.me()
        }

        #expect(user.kind == .recovery)
        #expect(user.userHandle == "AAEC")
        let recoveredAt = try #require(user.recoveredAt)
        #expect(abs(recoveredAt.timeIntervalSince1970 - 1_800_003_600.123) < 0.001)
    }

    @Test("ユーザー ID が UUID でなければ不正な応答とする")
    func meWithInvalidID() async {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "GET", "/me",
            json: #"{"id":"bad","email":"a@example.com","userHandle":"AAEC","kind":"normal"}"#)

        await #expect(throws: APIError.invalidResponse) {
            try await env.run {
                @Dependency(\.passkeyAPIGateway) var gateway
                _ = try await gateway.me()
            }
        }
    }

    @Test("パスキー一覧を変換する")
    func passkeysConversion() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "GET", "/passkeys",
            json: Fixture.passkeys(
                Fixture.passkey(), Fixture.passkey(id: "Y3JlZC0y", customName: "仕事用")))

        let passkeys = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.passkeys()
        }

        #expect(passkeys.map(\.id) == ["Y3JlZC0x", "Y3JlZC0y"])
        #expect(passkeys[1].customName == "仕事用")
        #expect(passkeys[0].algorithmName == "ES256")
        #expect(passkeys[0].createdAt == Date(timeIntervalSince1970: 1_800_003_600))
    }

    @Test("セッション一覧を変換し、現在のセッションを判別する")
    func sessionsConversion() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub("GET", "/sessions", json: Fixture.sessions(Fixture.session()))

        let sessions = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.sessions()
        }

        #expect(sessions.count == 1)
        #expect(sessions[0].id == Fixture.sessionID)
        #expect(sessions[0].current)
        #expect(sessions[0].deviceLabel == "iPhone")
    }

    @Test("パスキーを削除すると残っているパスキーの ID を返す")
    func deletePasskey() async throws {
        let env = TestEnvironment.signedIn()
        env.server.stub(
            "DELETE", "/passkeys/Y3JlZC0x", json: Fixture.deletePasskey(remaining: ["Y3JlZC0y"]))

        let remaining = try await env.run {
            @Dependency(\.passkeyAPIGateway) var gateway
            return try await gateway.deletePasskey("Y3JlZC0x")
        }

        #expect(remaining == ["Y3JlZC0y"])
    }
}
