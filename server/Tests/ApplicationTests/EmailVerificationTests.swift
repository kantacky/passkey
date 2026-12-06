import Domain
import Foundation
import Testing
import TestSupport
import WebAuthn

@testable import Application

@Suite("メールでの本人確認")
struct EmailVerificationTests {
  let harness = AuthHarness()

  @Test("新規登録の確認メールにはコードとリンクが入り、アドレスは正規化される")
  func signupMail() async throws {
    let started = try await harness.startVerification(email: "  User@Example.COM ", purpose: .signup)
    #expect(started.status == .pending)
    let mails = harness.outbox.messages(to: "user@example.com")
    #expect(mails.count == 1)
    #expect(harness.outbox.latestCode(to: "user@example.com") != nil)
    let link = try #require(harness.outbox.latestLink(to: "user@example.com"))
    #expect(link.hasPrefix("https://passkey.example.com"))
    #expect(link.contains("flow=\(started.id.uuidString)"))
  }

  @Test("不正なメールアドレスは拒否する", arguments: ["", "no-at-sign", String(repeating: "a", count: 320) + "@x"])
  func invalidEmail(email: String) async throws {
    await #expect(throws: AuthError.invalidRequest("メールアドレスが正しくありません")) {
      try await harness.startVerification(email: email, purpose: .signup)
    }
  }

  @Test("コードで確認するとフローは verified になる")
  func verifyByCode() async throws {
    let (started, result) = try await harness.verify(email: "user@example.com", purpose: .signup)
    #expect(result == .signupVerified)
    #expect(
      try await harness.app.getEmailVerificationStatus.execute(id: started.id, secret: started.secret)
        == .verified)
  }

  @Test("リンクのトークンでも確認できる")
  func verifyByToken() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let token = try #require(harness.outbox.latestLinkToken(to: "user@example.com"))
    let result = try await harness.app.verifyEmail.execute(
      id: started.id, secret: started.secret, token: token, code: nil, userAgent: nil)
    #expect(result == .signupVerified)
  }

  @Test("token と code は片方だけ指定する")
  func tokenXorCode() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    for (token, code): (String?, String?) in [(nil, nil), ("t", "123456")] {
      await #expect(throws: AuthError.self) {
        try await harness.app.verifyEmail.execute(
          id: started.id, secret: started.secret, token: token, code: code, userAgent: nil)
      }
    }
  }

  @Test("別の端末（シークレット違い）からは確認できない")
  func deviceMismatch() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
    await #expect(throws: AuthError.deviceMismatch) {
      try await harness.app.verifyEmail.execute(
        id: started.id, secret: "wrong", token: nil, code: code, userAgent: nil)
    }
    await #expect(throws: AuthError.deviceMismatch) {
      try await harness.app.getEmailVerificationStatus.execute(id: started.id, secret: "wrong")
    }
    #expect(
      try await harness.app.getEmailVerificationStatus.execute(id: started.id, secret: started.secret)
        == .pending)
  }

  @Test("存在しないフローは notFound")
  func unknownFlow() async throws {
    await #expect(throws: AuthError.notFound) {
      try await harness.app.verifyEmail.execute(
        id: UUID(), secret: "s", token: nil, code: "123456", userAgent: nil)
    }
  }

  @Test("誤ったコード・形式違いのコードは invalidCode")
  func wrongCode() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
    let wrong = code == "000000" ? "111111" : "000000"
    for candidate in [wrong, "12345", "abcdef"] {
      await #expect(throws: AuthError.invalidCode) {
        try await harness.app.verifyEmail.execute(
          id: started.id, secret: started.secret, token: nil, code: candidate, userAgent: nil)
      }
    }
  }

  @Test("コードを 5 回間違えるとフローが無効になる")
  func tooManyWrongCodes() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
    let wrong = code == "000000" ? "111111" : "000000"
    for _ in 0..<5 {
      _ = try? await harness.app.verifyEmail.execute(
        id: started.id, secret: started.secret, token: nil, code: wrong, userAgent: nil)
    }
    await #expect(throws: AuthError.flowExpired) {
      try await harness.app.verifyEmail.execute(
        id: started.id, secret: started.secret, token: nil, code: code, userAgent: nil)
    }
  }

  @Test("有効期限を過ぎると expired になり確認できない")
  func expiry() async throws {
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
    harness.clock.advance(by: 601)
    #expect(
      try await harness.app.getEmailVerificationStatus.execute(id: started.id, secret: started.secret)
        == .expired)
    await #expect(throws: AuthError.flowExpired) {
      try await harness.app.verifyEmail.execute(
        id: started.id, secret: started.secret, token: nil, code: code, userAgent: nil)
    }
  }

  @Test("やり直すと前のフローは無効になる")
  func restartInvalidatesPrevious() async throws {
    let first = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    let firstCode = try #require(harness.outbox.latestCode(to: "user@example.com"))
    harness.clock.advance(by: 61)
    _ = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    await #expect(throws: AuthError.flowExpired) {
      try await harness.app.verifyEmail.execute(
        id: first.id, secret: first.secret, token: nil, code: firstCode, userAgent: nil)
    }
  }

  @Test("60 秒以内の再送はメールを送らない")
  func resendInterval() async throws {
    _ = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    _ = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    #expect(harness.outbox.messages(to: "user@example.com").count == 1)
    harness.clock.advance(by: 60)
    _ = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    #expect(harness.outbox.messages(to: "user@example.com").count == 2)
  }

  @Test("同じアドレスへのメールは 1 時間に 5 通まで")
  func mailsPerEmailLimit() async throws {
    for _ in 0..<7 {
      _ = try await harness.startVerification(email: "user@example.com", purpose: .signup)
      harness.clock.advance(by: 61)
    }
    #expect(harness.outbox.messages(to: "user@example.com").count == 5)
  }

  @Test("同じ IP からは 1 時間に 20 回まで")
  func ipLimit() async throws {
    for index in 0..<20 {
      _ = try await harness.startVerification(email: "user\(index)@example.com", purpose: .signup)
    }
    do {
      _ = try await harness.startVerification(email: "late@example.com", purpose: .signup)
      Issue.record("rate limit was not applied")
    } catch let error as AuthError {
      #expect(error.code == "rate_limited")
      #expect((error.retryAfter ?? 0) > 0)
    }
    harness.clock.advance(by: 3600)
    _ = try await harness.startVerification(email: "late@example.com", purpose: .signup)
  }

  @Test("登録済みのアドレスへの新規登録は、存在を明かさない案内メールになる")
  func signupForExistingAccount() async throws {
    _ = try await harness.signUp(email: "user@example.com")
    harness.outbox.clear()
    harness.clock.advance(by: 61)
    let started = try await harness.startVerification(email: "user@example.com", purpose: .signup)
    #expect(started.status == .pending)
    #expect(harness.outbox.messages(to: "user@example.com").count == 1)
    #expect(harness.outbox.latestCode(to: "user@example.com") == nil)
  }

  @Test("未登録のアドレスへの回復は、コードのない案内メールになる")
  func recoveryForUnknownAccount() async throws {
    _ = try await harness.startVerification(email: "nobody@example.com", purpose: .recovery)
    #expect(harness.outbox.messages(to: "nobody@example.com").count == 1)
    #expect(harness.outbox.latestCode(to: "nobody@example.com") == nil)
  }
}

@Suite("再認証とメールアドレス変更")
struct ReauthenticationAndEmailChangeTests {
  let harness = AuthHarness()

  @Test("再認証ではメールアドレスを指定できず、サインインが必要")
  func reauthenticationPreconditions() async throws {
    let account = try await harness.signUp()
    await #expect(throws: AuthError.self) {
      try await harness.startVerification(
        email: "user@example.com", purpose: .reauthentication, context: account.context)
    }
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.startVerification(email: nil, purpose: .reauthentication)
    }
  }

  @Test("再認証するとトークンが更新され、古いトークンは使えない")
  func reauthenticationRotatesToken() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 400)
    let (_, result) = try await harness.verify(
      email: nil, purpose: .reauthentication, context: account.context)
    guard case .reauthenticated(let issued) = result else {
      Issue.record("unexpected \(result)")
      return
    }
    #expect(issued.token != account.token)
    #expect(issued.session.reauthenticatedAt == harness.clock.now)
    await #expect(throws: AuthError.unauthenticated) {
      try await harness.context(token: account.token)
    }
    #expect(try await harness.context(token: issued.token).user.id == account.user.id)
  }

  @Test("別のセッションで始めた再認証は完了できない")
  func reauthenticationOtherSession() async throws {
    let account = try await harness.signUp()
    let other = try await harness.signIn()
    let otherContext = try await harness.context(token: other.session.token)
    let started = try await harness.startVerification(
      email: nil, purpose: .reauthentication, context: account.context)
    let code = try #require(harness.outbox.latestCode(to: "user@example.com"))
    await #expect(throws: AuthError.deviceMismatch) {
      try await harness.app.verifyEmail.execute(
        id: started.id, secret: started.secret, token: nil, code: code, context: otherContext,
        userAgent: nil)
    }
  }

  @Test("メールアドレス変更には新鮮な再認証が必要")
  func emailChangeRequiresReauthentication() async throws {
    let account = try await harness.signUp()
    harness.clock.advance(by: 301)
    await #expect(throws: AuthError.reauthenticationRequired) {
      try await harness.startVerification(
        email: "new@example.com", purpose: .emailChange, context: account.context)
    }
  }

  @Test("メールアドレスを変更すると新しいアドレスでサインインでき、旧アドレスに通知が届く")
  func emailChange() async throws {
    let account = try await harness.signUp()
    let context = try await harness.reauthenticate(account.context)
    let (_, result) = try await harness.verify(
      email: "New@Example.com", purpose: .emailChange, context: context)
    guard case .emailChanged(let issued, let email) = result else {
      Issue.record("unexpected \(result)")
      return
    }
    #expect(email == "new@example.com")
    let changed = try await harness.context(token: issued.token)
    #expect(changed.user.email == "new@example.com")
    #expect(try await harness.repository.user(email: "user@example.com") == nil)
    #expect(!harness.outbox.messages(to: "user@example.com").isEmpty)
  }

  @Test("他人が使っているアドレスには変更できない")
  func emailChangeToTakenAddress() async throws {
    let account = try await harness.signUp(email: "user@example.com")
    _ = try await harness.signUp(email: "taken@example.com")
    let context = try await harness.reauthenticate(account.context)
    harness.outbox.clear()
    let started = try await harness.startVerification(
      email: "taken@example.com", purpose: .emailChange, context: context)
    // 使用中であることは、そのアドレスの持ち主にだけ伝える
    #expect(harness.outbox.messages(to: "taken@example.com").count == 1)
    #expect(harness.outbox.latestCode(to: "taken@example.com") == nil)
    await #expect(throws: AuthError.self) {
      try await harness.app.verifyEmail.execute(
        id: started.id, secret: started.secret, token: nil, code: "000000", context: context,
        userAgent: nil)
    }
  }
}
