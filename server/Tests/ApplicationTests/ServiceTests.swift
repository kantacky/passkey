import Domain
import Foundation
import Infrastructure
import Testing
import TestSupport
import WebAuthn

@testable import Application

@Suite("SecurityUtils")
struct SecurityUtilsTests {
  @Test("トークンは base64url で 256 ビット")
  func token() {
    let token = SecurityUtils.randomToken()
    #expect(token.count == 43)
    #expect(token.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil)
    #expect(SecurityUtils.randomToken() != token)
  }

  @Test("コードは 6 桁の数字")
  func code() {
    for _ in 0..<100 {
      let code = SecurityUtils.randomCode()
      #expect(code.count == 6)
      #expect(code.allSatisfy { $0.isNumber })
    }
  }

  @Test("SHA-256 のテストベクタ")
  func sha256() {
    #expect(
      SecurityUtils.sha256Hex("abc")
        == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    #expect(SecurityUtils.sha256("abc").count == 32)
  }

  @Test(
    "IP は IPv6 なら /64 にまとめる",
    arguments: [
      ("2001:0db8:0000:0000:abcd:0000:0000:0001", "2001:db8:0:0::/64"),
      ("2001:db8::ffff", "2001:db8:0:0::/64"),
      ("192.0.2.10", "192.0.2.10"),
    ])
  func clientIP(input: String, expected: String) {
    #expect(SecurityUtils.normalizeClientIP(input) == expected)
  }

  @Test("時間窓は時の始まり")
  func hourWindow() {
    let date = Date(timeIntervalSince1970: 3600 * 10 + 1234)
    #expect(SecurityUtils.hourWindowStart(for: date) == Date(timeIntervalSince1970: 3600 * 10))
  }

  @Test("UUID v7 は版・バリアントのビットと時刻順を持つ")
  func uuidv7() {
    let earlier = SecurityUtils.uuidv7(at: Date(timeIntervalSince1970: 1_700_000_000))
    let later = SecurityUtils.uuidv7(at: Date(timeIntervalSince1970: 1_700_000_001))
    #expect(earlier.uuid.6 & 0xf0 == 0x70)
    #expect(earlier.uuid.8 & 0xc0 == 0x80)
    #expect(earlier.uuidString < later.uuidString)
  }

  @Test(
    "User-Agent から端末名を作る",
    arguments: [
      (AuthHarness.userAgent, ClientKind.web, "Safari (macOS)"),
      ("Mozilla/5.0 (Windows NT 10.0) Chrome/120.0 Safari/537.36", .web, "Chrome (Windows)"),
      ("Mozilla/5.0 (Windows NT 10.0) Chrome/120.0 Safari/537.36 Edg/120.0", .web, "Edge (Windows)"),
      ("Mozilla/5.0 (X11; Linux x86_64; rv:120.0) Gecko/20100101 Firefox/120.0", .web, "Firefox (Linux)"),
      ("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/604.1", .web, "Safari (iOS)"),
      ("Passkey-iOS/1.0 (iPhone)", .ios, "Passkey-iOS/1.0 (iPhone)"),
      ("", .web, "不明なブラウザ"),
      ("", .ios, "iOS アプリ"),
    ])
  func deviceLabel(userAgent: String, client: ClientKind, expected: String) {
    #expect(SecurityUtils.deviceLabel(userAgent: userAgent, client: client) == expected)
  }
}

@Suite("MailComposer")
struct MailComposerTests {
  let composer = MailComposer(
    configuration: AuthHarness.defaultConfiguration(), now: { TestClock.epoch })

  @Test("Web と iOS でリンクの行き先が違う")
  func magicLink() {
    let id = UUID()
    #expect(
      composer.magicLink(flowID: id, token: "t", client: .web)
        == "https://passkey.example.com/verify?flow=\(id.uuidString)#token=t")
    #expect(
      composer.magicLink(flowID: id, token: "t", client: .ios)
        == "https://passkey.example.com/app/verify?flow=\(id.uuidString)#token=t")
  }

  @Test("確認メールは件名と本文にコードが入る", arguments: VerificationPurpose.allCases)
  func verification(purpose: VerificationPurpose) {
    let mail = composer.verification(
      email: "a@example.com", purpose: purpose, flowID: UUID(), token: "tok", code: "123456",
      client: .web)
    #expect(mail.to == "a@example.com")
    #expect(mail.subject.hasPrefix("【123456】"))
    #expect(RecordingMailOutboxProbe.code(in: mail.text) == "123456")
  }

  @Test("国コードは日本語の国名に、不正なら「不明」")
  func country() {
    #expect(MailComposer.countryDisplayName("jp") == "日本")
    #expect(MailComposer.countryDisplayName(nil) == "不明")
    #expect(MailComposer.countryDisplayName("<script>") == "不明")
  }

  @Test("メールアドレスを伏せる")
  func mask() {
    #expect(MailComposer.maskEmail("user@example.com") == "u***@example.com")
    #expect(MailComposer.maskEmail("invalid") == "***")
  }

  @Test("通知メールに操作・端末・国が入る")
  func notification() {
    let mail = composer.notification(
      email: "a@example.com", operation: "パスキー削除", deviceLabel: "Safari (macOS)", country: "US")
    #expect(mail.subject.contains("パスキー削除"))
    #expect(mail.text.contains("Safari (macOS)"))
    #expect(mail.text.contains("アメリカ合衆国"))
  }
}

/// RecordingMailOutbox と同じ抽出規則
enum RecordingMailOutboxProbe {
  static func code(in text: String) -> String? {
    guard let range = text.range(of: #"確認コード: (\d{6})"#, options: .regularExpression)
    else { return nil }
    return String(text[range].suffix(6))
  }
}

@Suite("PasskeyPresenter")
struct PasskeyPresenterTests {
  let aaguid = UUID(uuidString: "fbfc3007-154e-4ecc-8c0b-6e020557d7bd")!

  func passkey(name: String? = nil, aaguid: UUID?) -> Passkey {
    var passkey = Passkey(
      id: Data([0xfb, 0xff]), userID: UUID(), publicKey: Data([1]), alg: -7, signCount: 0,
      aaguid: aaguid, transports: ["internal"], uvInitialized: true, backupEligible: true,
      backupState: true, createdAt: Date(timeIntervalSince1970: 1_800_000_000))
    passkey.name = name
    return passkey
  }

  @Test("提供元が分かれば既定名に使い、アイコンも付ける")
  func knownProvider() {
    let presenter = PasskeyPresenter(
      catalog: AAGUIDCatalog(entries: [
        aaguid.uuidString.lowercased(): AAGUIDCatalogEntry(
          name: "iCloud キーチェーン", iconDark: "dark", iconLight: "light")
      ]))
    let presented = presenter.present(passkey(aaguid: aaguid))
    #expect(presented.id == "-_8")
    #expect(presented.providerName == "iCloud キーチェーン")
    #expect(presented.name.hasPrefix("iCloud キーチェーン（2027/01/"))
    #expect(presented.iconLight == "light")
    #expect(presented.iconDark == "dark")
  }

  @Test("提供元が分からなければ「パスキー」、名前があればそれを使う")
  func fallback() {
    let presenter = PasskeyPresenter(catalog: AAGUIDCatalog(entries: [:]))
    #expect(presenter.present(passkey(aaguid: nil)).name.hasPrefix("パスキー（"))
    let named = presenter.present(passkey(name: "仕事用", aaguid: aaguid))
    #expect(named.name == "仕事用")
    #expect(named.customName == "仕事用")
  }
}

@Suite("ReauthenticationPolicy")
struct ReauthenticationPolicyTests {
  func context(kind: SessionKind, reauthenticatedAt: Date?) -> AuthenticatedContext {
    let now = TestClock.epoch
    let user = User(id: UUID(), userHandle: Data([1]), email: "a@example.com", createdAt: now)
    let session = Session(
      id: UUID(), userID: user.id, tokenHash: Data([1]), kind: kind, deviceLabel: "x",
      reauthenticatedAt: reauthenticatedAt, createdAt: now, lastSeenAt: now,
      expiresAt: now.addingTimeInterval(3600))
    return AuthenticatedContext(user: user, session: session)
  }

  @Test("5 分以内の再認証だけを認める")
  func freshness() throws {
    let clock = TestClock()
    let policy = ReauthenticationPolicy(
      configuration: AuthHarness.defaultConfiguration(), now: clock.provider)
    let fresh = context(kind: .normal, reauthenticatedAt: clock.now)
    try policy.require(fresh)
    clock.advance(by: 299)
    try policy.require(fresh)
    clock.advance(by: 1)
    #expect(throws: AuthError.reauthenticationRequired) { try policy.require(fresh) }
    #expect(throws: AuthError.reauthenticationRequired) {
      try policy.require(context(kind: .normal, reauthenticatedAt: nil))
    }
  }

  @Test("回復セッションは常に拒否する")
  func recovery() {
    let clock = TestClock()
    let policy = ReauthenticationPolicy(
      configuration: AuthHarness.defaultConfiguration(), now: clock.provider)
    #expect(throws: AuthError.recoverySessionRestricted) {
      try policy.require(context(kind: .recovery, reauthenticatedAt: clock.now))
    }
  }
}

@Suite("RateLimiter")
struct RateLimiterTests {
  @Test("時間窓ごとに数え、窓が変わるとリセットされる")
  func counts() async throws {
    let limiter = RateLimiter(repository: InMemoryAuthRepository())
    let start = Date(timeIntervalSince1970: 3600 * 100)
    #expect(try await limiter.hit("k", at: start) == 1)
    #expect(try await limiter.hit("k", at: start.addingTimeInterval(10)) == 2)
    #expect(try await limiter.hit("other", at: start) == 1)
    #expect(try await limiter.hit("k", at: start.addingTimeInterval(3600)) == 1)
  }

  @Test("Retry-After は次の窓までの秒数")
  func retryAfter() {
    let error = RateLimiter.rateLimited(at: Date(timeIntervalSince1970: 3600 * 100 + 600))
    #expect(error.code == "rate_limited")
    #expect(error.retryAfter == 3000)
  }
}
