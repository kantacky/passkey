#if canImport(SQLite3)
  import Application
  import Domain
  import Foundation
  import Hummingbird
  import HummingbirdTesting
  import Infrastructure
  import Testing
  import TestSupport

  @testable import Presentation

  /// HTTP → ユースケース → D1（SQLite で再現）を本物どおりにつなぎ、認証器だけソフトウェアにする
  func withServer(
    _ body: @Sendable (AuthHarness, any TestClientProtocol) async throws -> Void
  ) async throws {
    let harness = AuthHarness(repository: D1AuthRepository(executor: try SQLiteD1Executor()))
    let server = Hummingbird.Application(router: try APIBuilder(app: harness.app).router())
    try await server.test(.router) { client in try await body(harness, client) }
  }

  /// 画面の操作に相当する手順
  struct User {
    let harness: AuthHarness
    let driver: HTTPDriver
    var email: String

    init(_ harness: AuthHarness, _ client: any TestClientProtocol, mode: HTTPDriver.Mode, email: String) {
      self.harness = harness
      self.driver = HTTPDriver(client: client, mode: mode)
      self.email = email
    }

    /// メールでの本人確認を始め、届いたコード（またはリンク）で確かめる
    @discardableResult
    func verifyEmail(purpose: String, email: String? = nil, useLink: Bool = false) async throws
      -> HTTPResult
    {
      var body: [String: Any] = ["purpose": purpose]
      if let email { body["email"] = email }
      let started = try await driver.send(.post, "/email-verifications", json: body)
      #expect(started.status == .accepted)
      driver.remember(started)
      let id = try #require(started.string("id"))
      let mailbox = EmailAddress.normalize(email ?? self.email)
      let verifyBody: [String: Any] =
        useLink
        ? ["token": try #require(harness.outbox.latestLinkToken(to: mailbox))]
        : ["code": try #require(harness.outbox.latestCode(to: mailbox))]
      let verified = try await driver.send(
        .post, "/email-verifications/\(id)/verify", json: verifyBody)
      #expect(verified.status == .ok)
      driver.remember(verified)
      return verified
    }

    /// 登録オプションを取り、認証器でパスキーを作って登録する
    @discardableResult
    func registerPasskey(expect status: HTTPResponse.Status = .ok) async throws -> HTTPResult {
      let options = try await driver.send(.post, "/registrations/options")
      #expect(options.status == .ok)
      let challenge = try #require(WebAuthnJSON.data(base64URL: options.string("challenge")))
      let userID = try #require(
        WebAuthnJSON.data(base64URL: (options.json["user"] as? [String: Any])?["id"] as? String))
      let credential = harness.authenticator.makeCredential(
        challenge: challenge, userHandle: userID)
      let result = try await driver.send(
        .post, "/registrations", json: WebAuthnJSON.registration(credential))
      #expect(result.status == status)
      driver.remember(result)
      return result
    }

    @discardableResult
    func signIn(userHandle: Data? = nil) async throws -> HTTPResult {
      let options = try await driver.send(.post, "/authentications/options")
      let challenge = try #require(WebAuthnJSON.data(base64URL: options.string("challenge")))
      let assertion = try harness.authenticator.getAssertion(
        challenge: challenge, userHandle: userHandle)
      let result = try await driver.send(
        .post, "/authentications", json: WebAuthnJSON.authentication(assertion))
      driver.remember(result)
      return result
    }

    func signUp(useLink: Bool = false) async throws -> HTTPResult {
      try await verifyEmail(purpose: "signup", email: email, useLink: useLink)
      return try await registerPasskey()
    }

    func me() async throws -> HTTPResult { try await driver.send(.get, "/me") }

    func passkeyIDs() async throws -> [String] {
      let result = try await driver.send(.get, "/passkeys")
      return (result.json["passkeys"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
    }

    func sessions() async throws -> [[String: Any]] {
      (try await driver.send(.get, "/sessions").json["sessions"] as? [[String: Any]]) ?? []
    }
  }

  @Suite("エンドツーエンド（HTTP + D1）")
  struct EndToEndTests {
    @Test("Web: 新規登録 → サインアウト → パスキーでサインイン", arguments: [false, true])
    func webSignupAndSignIn(useLink: Bool) async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .web, email: "User@Example.com")
        let registered = try await user.signUp(useLink: useLink)
        #expect(registered.string("token") == nil)
        #expect(user.driver.cookies["__Host-session"] != nil)
        #expect(user.driver.cookies["__Host-flow"] == nil)
        let me = try await user.me()
        #expect(me.string("email") == "user@example.com")
        #expect(me.string("kind") == "normal")

        #expect(try await user.driver.send(.delete, "/sessions/current").status == .noContent)
        #expect(try await user.me().status == .unauthorized)

        let signedIn = try await user.signIn()
        #expect(signedIn.status == .ok)
        #expect(try await user.me().string("email") == "user@example.com")
      }
    }

    @Test("iOS: Bearer トークンと X-Flow-Secret で新規登録・サインインする")
    func iosSignupAndSignIn() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .ios, email: "ios@example.com")
        let registered = try await user.signUp()
        #expect(registered.setCookies.isEmpty)
        let token = try #require(registered.string("token"))
        #expect(user.driver.bearer == token)
        #expect(try await user.me().string("email") == "ios@example.com")
        let link = try #require(harness.outbox.latestLink(to: "ios@example.com"))
        #expect(link.contains("/app/verify?flow="))

        user.driver.bearer = nil
        let signedIn = try await user.signIn()
        #expect(signedIn.status == .ok)
        #expect(signedIn.string("token") != token)
        #expect(try await user.sessions().count == 2)
      }
    }

    @Test("確認前・別端末・二重登録は登録できない")
    func signupGuards() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .web, email: "user@example.com")
        let started = try await user.driver.send(
          .post, "/email-verifications", json: ["email": "user@example.com", "purpose": "signup"])
        let id = try #require(started.string("id"))
        // 確認前
        #expect(try await user.driver.send(.post, "/registrations/options").status != .ok)
        // 別端末（フロー Cookie なし）ではコードを入れても確かめられない
        let other = HTTPDriver(client: client, mode: .web)
        let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
        let stolen = try await other.send(
          .post, "/email-verifications/\(id)/verify", json: ["code": code])
        #expect(stolen.errorCode == "device_mismatch")

        #expect(
          try await user.driver.send(
            .post, "/email-verifications/\(id)/verify", json: ["code": code]
          ).status == .ok)
        let status = try await user.driver.send(.get, "/email-verifications/\(id)")
        #expect(status.string("status") == "verified")
        try await user.registerPasskey()
        let consumed = try await user.driver.send(.get, "/email-verifications/\(id)")
        #expect(consumed.status != .ok || consumed.string("status") == "consumed")
      }
    }

    @Test("再認証してパスキーを追加し、名前を変えて、古いほうを削除する")
    func managePasskeys() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .web, email: "user@example.com")
        try await user.signUp()
        let first = try await user.passkeyIDs()
        #expect(first.count == 1)

        // 再認証なしでは追加できない
        let denied = try await user.driver.send(.post, "/registrations/options")
        #expect(denied.errorCode == "reauthentication_required")

        harness.clock.advance(by: 61)
        try await user.verifyEmail(purpose: "reauthentication")
        let added = try await user.registerPasskey()
        #expect(added.json["passkey"] != nil)
        let ids = try await user.passkeyIDs()
        #expect(ids.count == 2)
        let newID = try #require(ids.first { $0 != first[0] })

        let renamed = try await user.driver.send(
          .patch, "/passkeys/\(newID)", json: ["name": "仕事用 Mac"])
        #expect(renamed.string("name") == "仕事用 Mac")
        let reset = try await user.driver.send(
          .patch, "/passkeys/\(newID)", json: ["name": NSNull()])
        #expect(reset.string("customName") == nil)

        let deleted = try await user.driver.send(.delete, "/passkeys/\(first[0])")
        #expect(deleted.status == .ok)
        #expect(deleted.json["allAcceptedCredentialIds"] as? [String] == [newID])
        let last = try await user.driver.send(.delete, "/passkeys/\(newID)")
        #expect(last.status == .conflict)
        #expect(last.errorCode == "last_passkey")
      }
    }

    @Test("他の端末のセッションを確かめて失効させる")
    func manageSessions() async throws {
      try await withServer { harness, client in
        let laptop = User(harness, client, mode: .web, email: "user@example.com")
        try await laptop.signUp()
        let phone = User(harness, client, mode: .ios, email: "user@example.com")
        let tablet = User(harness, client, mode: .ios, email: "user@example.com")
        #expect(try await phone.signIn().status == .ok)
        #expect(try await tablet.signIn().status == .ok)

        let sessions = try await laptop.sessions()
        #expect(sessions.count == 3)
        #expect(sessions.filter { $0["isCurrent"] as? Bool == true }.count == 1)
        let phoneSession = try #require(
          try await phone.sessions().first { $0["isCurrent"] as? Bool == true }?["id"] as? String)

        #expect(
          try await laptop.driver.send(.delete, "/sessions/\(phoneSession)").status == .noContent)
        #expect(try await phone.me().status == .unauthorized)
        #expect(try await tablet.me().status == .ok)

        #expect(
          try await laptop.driver.send(.post, "/sessions/revoke-others").status == .noContent)
        #expect(try await tablet.me().status == .unauthorized)
        #expect(try await laptop.sessions().count == 1)
      }
    }

    @Test("メールアドレスを変更し、新しいアドレスで以降の確認が届く")
    func changeEmail() async throws {
      try await withServer { harness, client in
        var user = User(harness, client, mode: .web, email: "old@example.com")
        try await user.signUp()
        harness.clock.advance(by: 61)
        try await user.verifyEmail(purpose: "reauthentication")
        let changed = try await user.verifyEmail(purpose: "email_change", email: "new@example.com")
        #expect(changed.string("email") == "new@example.com")
        #expect(try await user.me().string("email") == "new@example.com")
        #expect(
          harness.outbox.messages(to: "old@example.com").contains {
            $0.subject.contains("メールアドレス変更")
          })

        user.email = "new@example.com"
        harness.clock.advance(by: 301)
        try await user.verifyEmail(purpose: "reauthentication")
        #expect(try await user.driver.send(.post, "/registrations/options").status == .ok)
      }
    }

    @Test("アカウント回復: 回復セッションで新しいパスキーを作ると他のセッションは失効する")
    func recovery() async throws {
      try await withServer { harness, client in
        let original = User(harness, client, mode: .web, email: "user@example.com")
        try await original.signUp()

        let lost = User(harness, client, mode: .web, email: "user@example.com")
        let verified = try await lost.verifyEmail(purpose: "recovery", email: "user@example.com")
        #expect(verified.string("kind") == "recovery")
        #expect(try await lost.me().string("kind") == "recovery")
        #expect(try await lost.driver.send(.get, "/passkeys").errorCode == "recovery_session_restricted")

        try await lost.registerPasskey()
        #expect(try await lost.me().string("kind") == "normal")
        #expect(try await original.me().status == .unauthorized)
        #expect(try await lost.passkeyIDs().count == 2)
        #expect(harness.outbox.messages(to: "user@example.com").contains { $0.subject.contains("回復") })
      }
    }

    @Test("アカウント削除後は同じアドレスで登録し直せる")
    func deleteAccount() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .ios, email: "user@example.com")
        try await user.signUp()
        let denied = try await user.driver.send(.delete, "/me")
        #expect(denied.errorCode == "reauthentication_required")

        harness.clock.advance(by: 61)
        try await user.verifyEmail(purpose: "reauthentication")
        #expect(try await user.driver.send(.delete, "/me").status == .noContent)
        #expect(try await user.me().status == .unauthorized)
        // 消したユーザーのパスキーではサインインできない
        #expect(try await user.signIn().errorCode == "unknown_credential")

        harness.clock.advance(by: 61)
        let again = User(harness, client, mode: .ios, email: "user@example.com")
        #expect(try await again.signUp().status == .ok)
      }
    }

    @Test("既存アドレスでの新規登録は応答を変えず、レート制限は 429 を返す")
    func enumerationAndRateLimit() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .web, email: "user@example.com")
        try await user.signUp()
        harness.clock.advance(by: 61)
        let attacker = HTTPDriver(client: client, mode: .ios)
        attacker.clientIP = "198.51.100.7"
        let existing = try await attacker.send(
          .post, "/email-verifications", json: ["email": "user@example.com", "purpose": "signup"])
        let fresh = try await attacker.send(
          .post, "/email-verifications", json: ["email": "nobody@example.com", "purpose": "signup"])
        #expect(existing.status == fresh.status)
        #expect(Set(existing.json.keys) == Set(fresh.json.keys))

        var last: HTTPResult?
        for index in 0..<19 {
          last = try await attacker.send(
            .post, "/email-verifications", json: ["email": "x\(index)@example.com", "purpose": "signup"])
        }
        #expect(last?.status == .tooManyRequests)
      }
    }

    @Test("期限切れのデータは掃除される")
    func cleanup() async throws {
      try await withServer { harness, client in
        let user = User(harness, client, mode: .web, email: "user@example.com")
        try await user.signUp()
        _ = try await user.driver.send(.post, "/authentications/options")
        harness.clock.advance(by: 49 * 3600)
        let counts = try await harness.app.cleanupExpiredRecords.execute()
        #expect(counts.sessions == 1)
        #expect(counts.challenges == 1)
        #expect(counts.rateLimitCounters >= 1)
        #expect(try await user.me().status == .unauthorized)
      }
    }
  }
#endif
