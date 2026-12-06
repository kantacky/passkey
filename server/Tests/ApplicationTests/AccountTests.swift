import Domain
import Foundation
import Testing
import TestSupport
import WebAuthn

@testable import Application

@Suite("セッション")
struct SessionTests {
  let harness = AuthHarness()

  @Test("無効なトークンは unauthenticated")
  func unknownToken() async throws {
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: "nope")
    }
  }

  @Test("アイドル時間を過ぎたセッションは使えない")
  func idleTimeout() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 3601)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
  }

  @Test("使い続ければ絶対期限まで延長され、絶対期限で切れる")
  func absoluteLifetime() async throws {
    let account = try await harness.signUp()
    for _ in 0..<23 {
      harness.clock.advance(by: 3000)
      _ = try await harness.context(token: account.token)
    }
    harness.clock.advance(by: 24 * 3600 - 23 * 3000)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
  }

  @Test("lastSeenAt は 5 分ごとにだけ更新する")
  func touchInterval() async throws {
    let account = try await harness.signUp()
    let createdAt = account.context.session.lastSeenAt
    harness.clock.advance(by: 100)
    #expect(try await harness.context(token: account.token).session.lastSeenAt == createdAt)
    harness.clock.advance(by: 300)
    #expect(try await harness.context(token: account.token).session.lastSeenAt == harness.clock.now)
  }

  @Test("一覧は自分のセッションだけで、今のセッションに印がつく")
  func list() async throws {
    let account = try await harness.signUp()
    _ = try await harness.signIn()
    let sessions = try await harness.app.listSessions.execute(context: account.context)
    #expect(sessions.count == 2)
    #expect(sessions.filter(\.isCurrent).map(\.id) == [account.context.session.id])
  }

  @Test("サインアウトでトークンが使えなくなる")
  func signOut() async throws {
    let account = try await harness.signUp()
    try await harness.app.signOut.execute(context: account.context)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
  }

  @Test("別のセッションを失効できるが、他人のセッションは notFound")
  func revoke() async throws {
    let account = try await harness.signUp()
    let other = try await harness.signIn()
    try await harness.app.revokeSession.execute(id: other.session.session.id, context: account.context)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: other.session.token)
    }

    let stranger = try await AuthHarness().signUp()
    await #expect(throws: AuthError.notFound) {
      try await harness.app.revokeSession.execute(
        id: stranger.context.session.id, context: account.context)
    }
  }

  @Test("他のセッションをまとめて失効できる")
  func revokeOthers() async throws {
    let account = try await harness.signUp()
    _ = try await harness.signIn()
    _ = try await harness.signIn()
    try await harness.app.revokeOtherSessions.execute(context: account.context)
    let sessions = try await harness.repository.sessions(userID: account.user.id)
    #expect(sessions.map(\.id) == [account.context.session.id])
  }

  @Test("セッション数の上限を超えると古いものから消える")
  func maximumSessions() async throws {
    let harness = AuthHarness(
      configuration: AuthConfiguration(
        rpID: AuthHarness.rpID, origin: AuthHarness.origin, maximumSessionsPerUser: 3))
    let account = try await harness.signUp()
    for _ in 0..<3 {
      harness.clock.advance(by: 1)
      _ = try await harness.signIn()
    }
    let sessions = try await harness.repository.sessions(userID: account.user.id)
    #expect(sessions.count == 3)
    #expect(!sessions.map(\.id).contains(account.context.session.id))
  }

  @Test("期限切れのレコードを掃除する")
  func cleanup() async throws {
    _ = try await harness.signUp()
    _ = try await harness.startVerification(email: "other@example.com", purpose: .signup)
    _ = try await harness.app.getAuthenticationOptions.execute()
    harness.clock.advance(by: 49 * 3600)
    let counts = try await harness.app.cleanupExpiredRecords.execute()
    #expect(counts.challenges >= 1)
    #expect(counts.emailVerifications >= 1)
    #expect(counts.sessions == 1)
    #expect(counts.rateLimitCounters >= 1)
    let again = try await harness.app.cleanupExpiredRecords.execute()
    #expect(again == CleanupCounts(challenges: 0, emailVerifications: 0, sessions: 0, rateLimitCounters: 0))
  }
}

@Suite("パスキーの管理")
struct PasskeyManagementTests {
  let harness = AuthHarness()

  @Test("一覧・名前の変更・名前のリセット")
  func listAndRename() async throws {
    let account = try await harness.signUp()
    let listed = try await harness.app.listPasskeys.execute(context: account.context)
    #expect(listed.count == 1)
    let renamed = try await harness.app.renamePasskey.execute(
      credentialID: account.credentialID, name: "仕事用 Mac", context: account.context)
    #expect(renamed.name == "仕事用 Mac")
    #expect(renamed.customName == "仕事用 Mac")
    let reset = try await harness.app.renamePasskey.execute(
      credentialID: account.credentialID, name: nil, context: account.context)
    #expect(reset.customName == nil)
  }

  @Test("名前は 1〜64 文字", arguments: ["", String(repeating: "あ", count: 65)])
  func invalidName(name: String) async throws {
    let account = try await harness.signUp()
    await #expect(throws: AuthError.self) {
      try await harness.app.renamePasskey.execute(
        credentialID: account.credentialID, name: name, context: account.context)
    }
  }

  @Test("64 文字ちょうどは受け付ける")
  func maximumName() async throws {
    let account = try await harness.signUp()
    let name = String(repeating: "あ", count: 64)
    let renamed = try await harness.app.renamePasskey.execute(
      credentialID: account.credentialID, name: name, context: account.context)
    #expect(renamed.name == name)
  }

  @Test("他人のパスキーは変更・削除できない")
  func otherUsersPasskey() async throws {
    let account = try await harness.signUp(email: "a@example.com")
    let other = try await harness.signUp(email: "b@example.com")
    await #expect(throws: AuthError.notFound) {
      try await harness.app.renamePasskey.execute(
        credentialID: other.credentialID, name: "x", context: account.context)
    }
    await #expect(throws: AuthError.notFound) {
      try await harness.app.deletePasskey.execute(
        credentialID: other.credentialID, context: account.context)
    }
  }

  @Test("最後の 1 件は削除できず、2 件あれば削除して通知する")
  func delete() async throws {
    let account = try await harness.signUp()
    await #expect(throws: AuthError.lastPasskey) {
      try await harness.app.deletePasskey.execute(
        credentialID: account.credentialID, context: account.context)
    }
    let added = try await harness.addPasskey(try await harness.reauthenticate(account.context))
    harness.outbox.clear()
    let remaining = try await harness.app.deletePasskey.execute(
      credentialID: account.credentialID, context: account.context)
    #expect(remaining == [added.passkey.id])
    #expect(harness.outbox.messages(to: "user@example.com").count == 1)
  }
}

@Suite("アカウント回復")
struct RecoveryTests {
  let harness = AuthHarness()

  @Test("回復セッションで新しいパスキーを登録すると、既存のセッションはすべて失効する")
  func recovery() async throws {
    let account = try await harness.signUp()
    let oldCredential = account.credentialID
    let recovery = try await harness.startRecovery(email: "user@example.com")
    #expect(recovery.session.kind == .recovery)

    // 回復セッションは通常の API では使えない
    await #expect(throws: AuthError.self) {
      try await harness.context(token: recovery.token)
    }
    let context = try await harness.context(token: recovery.token, allowRecovery: true)
    await #expect(throws: AuthError.recoverySessionRestricted) {
      try await harness.app.listSessions.execute(context: context)
    }
    await #expect(throws: AuthError.recoverySessionRestricted) {
      try await harness.app.listPasskeys.execute(context: context)
    }

    let options = try await harness.app.getRegistrationOptions.execute(
      flowSecret: nil, context: context)
    let credential = harness.authenticator.makeCredential(
      challenge: Data(options.options.challenge), userHandle: Data(options.options.user.id))
    let result = try await harness.app.finishRegistration.execute(
      input: credential, flowSecret: nil, context: context, userAgent: nil, client: .web)
    let issued = try #require(result.issuedSession)
    #expect(issued.session.kind == .normal)

    let passkeys = try await harness.repository.passkeys(userID: account.user.id)
    #expect(Set(passkeys.map(\.id)) == [oldCredential, result.passkey.id])
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
    await #expect(throws: AuthError.self) {
      try await harness.context(token: recovery.token, allowRecovery: true)
    }
    #expect(try await harness.repository.user(id: account.user.id)?.recoveredAt == harness.clock.now)
  }

  @Test("回復セッションは 15 分で切れる")
  func recoveryExpiry() async throws {
    _ = try await harness.signUp()
    let recovery = try await harness.startRecovery(email: "user@example.com")
    harness.clock.advance(by: 901)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: recovery.token, allowRecovery: true)
    }
  }

  @Test("回復セッションでは再認証を始められない")
  func noReauthenticationFromRecovery() async throws {
    _ = try await harness.signUp()
    let recovery = try await harness.startRecovery(email: "user@example.com")
    let context = try await harness.context(token: recovery.token, allowRecovery: true)
    await #expect(throws: AuthError.recoverySessionRestricted) {
      try await harness.startVerification(email: nil, purpose: .reauthentication, context: context)
    }
  }
}

@Suite("アカウント削除")
struct DeleteAccountTests {
  let harness = AuthHarness()

  @Test("新鮮な再認証が必要")
  func requiresReauthentication() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 301)
    await #expect(throws: AuthError.reauthenticationRequired) {
      try await harness.app.deleteAccount.execute(context: account.context)
    }
  }

  @Test("削除するとすべて消え、同じアドレスで登録し直せる")
  func delete() async throws {
    let account = try await harness.signUp()
    let context = try await harness.reauthenticate(account.context)
    try await harness.app.deleteAccount.execute(context: context)
    #expect(try await harness.repository.user(id: account.user.id) == nil)
    #expect(try await harness.repository.passkeys(userID: account.user.id).isEmpty)
    #expect(try await harness.repository.sessions(userID: account.user.id).isEmpty)
    #expect(harness.outbox.messages(to: "user@example.com").last?.text.contains("ユーザー削除") == true)
    harness.clock.advance(by: 61)
    _ = try await harness.signUp()
  }
}
