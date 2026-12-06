import Domain
import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdTesting
import Testing
import TestSupport

@testable import Presentation

/// ルーターを InMemory のアプリケーションで動かし、HTTP の約束ごとを確かめる
func withAPI(
  _ harness: AuthHarness = AuthHarness(),
  _ body: @Sendable (AuthHarness, any TestClientProtocol) async throws -> Void
) async throws {
  let server = Application(router: try APIBuilder(app: harness.app).router())
  try await server.test(.router) { client in try await body(harness, client) }
}

@Suite("HTTP の資格情報と CSRF 対策")
struct CredentialPolicyTests {
  @Test("Cookie と Bearer は同時に使えない")
  func combinedCredentials() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      driver.bearer = "bearer"
      let result = try await driver.send(
        .post, "/email-verifications", json: ["email": "a@example.com", "purpose": "signup"],
        headers: [("Cookie", "__Host-session=cookie")])
      #expect(result.status == .badRequest)
      #expect(result.errorCode == "invalid_request")
    }
  }

  @Test("Cookie 付きの変更系リクエストは設定どおりの Origin が必要")
  func originMismatch() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .web, origin: "https://evil.example.com")
      driver.cookies["__Host-session"] = "x"
      let result = try await driver.send(
        .post, "/email-verifications", json: ["email": "a@example.com", "purpose": "signup"])
      #expect(result.status == .forbidden)
      #expect(result.errorCode == "origin_mismatch")
    }
  }

  @Test("フロー Cookie だけでも Origin を確かめる")
  func originMismatchWithFlowCookie() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .web, origin: "https://evil.example.com")
      driver.cookies["__Host-flow"] = "x"
      let result = try await driver.send(.post, "/registrations/options")
      #expect(result.errorCode == "origin_mismatch")
    }
  }

  @Test("Cookie のない読み取りは Origin を問わない")
  func safeRequestWithoutCookie() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .web, origin: "https://evil.example.com")
      let result = try await driver.send(.post, "/authentications/options")
      #expect(result.status == .ok)
    }
  }

  @Test("期限切れのセッション Cookie は未認証として扱う")
  func staleSessionCookie() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .web)
      driver.cookies["__Host-session"] = "stale"
      let r1 = try await driver.send(.get, "/me")
      #expect(r1.status == .unauthorized)
      let r2 = try await driver.send(.post, "/authentications/options")
      #expect(r2.status == .ok)
    }
  }
}

@Suite("リクエストとエラーの表現")
struct RequestAndErrorTests {
  @Test("読めない本文は invalid_request")
  func malformedBody() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      let result = try await driver.send(
        .post, "/email-verifications", json: ["email": "a@example.com", "purpose": "unknown"])
      #expect(result.status == .badRequest)
      #expect(result.errorCode == "invalid_request")
    }
  }

  @Test("パスの ID が不正なら 400")
  func invalidPathID() async throws {
    try await withAPI { harness, client in
      let account = try await harness.signUp()
      let driver = HTTPDriver(client: client, mode: .ios)
      driver.bearer = account.token
      let r3 = try await driver.send(.delete, "/sessions/not-a-uuid")
      #expect(r3.status == .badRequest)
      let r4 = try await driver.send(.patch, "/passkeys/!!!", json: ["name": "x"])
      #expect(r4.status == .badRequest)
    }
  }

  @Test("エラーは {error: {code, message}} で、ステータスはドメインの定義どおり")
  func errorShape() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      let result = try await driver.send(.get, "/me")
      #expect(result.status == .unauthorized)
      let error = try #require(result.json["error"] as? [String: Any])
      #expect(error["code"] as? String == "unauthenticated")
      #expect(error["message"] as? String == AuthError.unauthenticated.message)
    }
  }

  @Test("レート制限は 429 と Retry-After")
  func rateLimited() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      var last: HTTPResult?
      for index in 0..<21 {
        last = try await driver.send(
          .post, "/email-verifications", json: ["email": "u\(index)@example.com", "purpose": "signup"])
      }
      let result = try #require(last)
      #expect(result.status == .tooManyRequests)
      #expect(Int(result.headers[.retryAfter] ?? "") ?? 0 > 0)
    }
  }
}

@Suite("Web と iOS での秘密の受け渡し")
struct SecretTransportTests {
  @Test("Web はフローシークレットを Cookie だけで受け取る")
  func webFlowCookie() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .web)
      let result = try await driver.send(
        .post, "/email-verifications", json: ["email": "a@example.com", "purpose": "signup"])
      #expect(result.status == .accepted)
      #expect(result.setCookies.count == 1)
      let cookie = try #require(result.setCookies.first)
      #expect(cookie.hasPrefix("__Host-flow="))
      for attribute in ["HttpOnly", "Secure", "SameSite=Strict", "Path=/"] {
        #expect(cookie.contains(attribute))
      }
      #expect(result.string("secret") == nil)
    }
  }

  @Test("iOS はフローシークレットを本文で受け取り、Cookie は使わない")
  func iosFlowSecret() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      let result = try await driver.send(
        .post, "/email-verifications", json: ["email": "a@example.com", "purpose": "signup"])
      #expect(result.status == .accepted)
      #expect(result.setCookies.isEmpty)
      #expect(result.string("secret") != nil)
    }
  }

  @Test("Web のサインインはセッションを Cookie で返し、本文にトークンを入れない")
  func webSessionCookie() async throws {
    try await withAPI { harness, client in
      let account = try await harness.signUp()
      let driver = HTTPDriver(client: client, mode: .web)
      let options = try await driver.send(.post, "/authentications/options")
      let challenge = try #require(WebAuthnJSON.data(base64URL: options.string("challenge")))
      let assertion = try harness.authenticator.getAssertion(challenge: challenge)
      let result = try await driver.send(
        .post, "/authentications", json: WebAuthnJSON.authentication(assertion))
      #expect(result.status == .ok)
      #expect(result.string("token") == nil)
      #expect(driver.cookies["__Host-session"] != nil)
      let me = try await driver.send(.get, "/me")
      #expect(me.string("id") == account.user.id.uuidString)
      #expect(me.string("kind") == "normal")
    }
  }

  @Test("サインアウトでセッション Cookie を消す")
  func signOutClearsCookie() async throws {
    try await withAPI { harness, client in
      let account = try await harness.signUp()
      let driver = HTTPDriver(client: client, mode: .web)
      driver.cookies["__Host-session"] = account.token
      let result = try await driver.send(.delete, "/sessions/current")
      #expect(result.status == .noContent)
      #expect(result.setCookies.contains { $0.hasPrefix("__Host-session=;") && $0.contains("Max-Age=0") })
      #expect(driver.cookies["__Host-session"] == nil)
      await #expect(throws: AuthError.unauthenticated) {
        try await harness.context(token: account.token)
      }
    }
  }

  @Test("回復セッションの Cookie が残っていてもパスキーでサインインできる")
  func recoveryCookieDoesNotBlockSignIn() async throws {
    try await withAPI { harness, client in
      _ = try await harness.signUp()
      let recovery = try await harness.startRecovery(email: "user@example.com")
      let driver = HTTPDriver(client: client, mode: .web)
      driver.cookies["__Host-session"] = recovery.token
      let r5 = try await driver.send(.get, "/me")
      #expect(r5.string("kind") == "recovery")
      let r6 = try await driver.send(.get, "/sessions")
      #expect(r6.errorCode == "recovery_session_restricted")
      let options = try await driver.send(.post, "/authentications/options")
      let challenge = try #require(WebAuthnJSON.data(base64URL: options.string("challenge")))
      let assertion = try harness.authenticator.getAssertion(challenge: challenge)
      let result = try await driver.send(
        .post, "/authentications", json: WebAuthnJSON.authentication(assertion))
      #expect(result.status == .ok)
    }
  }
}

@Suite("WebAuthn オプションの JSON")
struct WebAuthnOptionsJSONTests {
  @Test("登録オプションは WebAuthn の JSON 表現で、登録済みのパスキーを除外する")
  func registrationOptions() async throws {
    try await withAPI { harness, client in
      let account = try await harness.signUp()
      let issued = try await harness.reauthenticateIssuing(account.context)
      let driver = HTTPDriver(client: client, mode: .ios)
      driver.bearer = issued.token
      let result = try await driver.send(.post, "/registrations/options")
      #expect(result.status == .ok)
      #expect((result.json["rp"] as? [String: Any])?["id"] as? String == AuthHarness.rpID)
      let user = try #require(result.json["user"] as? [String: Any])
      #expect(WebAuthnJSON.data(base64URL: user["id"] as? String) == account.user.userHandle)
      #expect(user["name"] as? String == "user@example.com")
      let params = try #require(result.json["pubKeyCredParams"] as? [[String: Any]])
      #expect(params.compactMap { $0["alg"] as? Int } == [-8, -7, -257])
      #expect(result.string("attestation") == "none")
      let selection = try #require(result.json["authenticatorSelection"] as? [String: Any])
      #expect(selection["residentKey"] as? String == "required")
      #expect(selection["userVerification"] as? String == "required")
      let excluded = try #require(result.json["excludeCredentials"] as? [[String: Any]])
      #expect(excluded.compactMap { $0["id"] as? String } == [account.credentialID.base64URL])
    }
  }

  @Test("サインインのオプションは rpId・UV 必須・タイムアウトを含む")
  func authenticationOptions() async throws {
    try await withAPI { _, client in
      let driver = HTTPDriver(client: client, mode: .ios)
      let result = try await driver.send(.post, "/authentications/options")
      #expect(result.string("rpId") == AuthHarness.rpID)
      #expect(result.string("userVerification") == "required")
      #expect(result.json["timeout"] as? Int == 240_000)
      #expect(WebAuthnJSON.data(base64URL: result.string("challenge"))?.count == 32)
    }
  }
}
