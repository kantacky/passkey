import Foundation
import Testing

@testable import Domain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Suite("EmailVerification の状態")
struct EmailVerificationStatusTests {
  func flow(
    verifiedAt: Date? = nil, verifiedExpiresAt: Date? = nil, consumedAt: Date? = nil,
    invalidatedAt: Date? = nil
  ) -> EmailVerification {
    EmailVerification(
      id: UUID(), email: "a@example.com", purpose: .signup, sessionID: nil, client: .web,
      tokenHash: Data(), codeHash: Data(), secretHash: Data(), createdAt: t0,
      verifiedAt: verifiedAt, verifiedExpiresAt: verifiedExpiresAt, consumedAt: consumedAt,
      invalidatedAt: invalidatedAt, expiresAt: t0.addingTimeInterval(600))
  }

  @Test("pending は expiresAt まで")
  func pending() {
    #expect(flow().status(at: t0) == .pending)
    #expect(flow().status(at: t0.addingTimeInterval(599)) == .pending)
    #expect(flow().status(at: t0.addingTimeInterval(600)) == .expired)
  }

  @Test("verified は verifiedExpiresAt まで（元の期限は見ない）")
  func verified() {
    let verified = flow(verifiedAt: t0, verifiedExpiresAt: t0.addingTimeInterval(900))
    #expect(verified.status(at: t0.addingTimeInterval(700)) == .verified)
    #expect(verified.status(at: t0.addingTimeInterval(900)) == .expired)
    #expect(flow(verifiedAt: t0).status(at: t0) == .expired)
  }

  @Test("consumed は最優先、無効化は expired")
  func terminal() {
    #expect(flow(consumedAt: t0, invalidatedAt: t0).status(at: t0) == .consumed)
    #expect(flow(invalidatedAt: t0).status(at: t0) == .expired)
  }
}

@Suite("Session の判定")
struct SessionPredicateTests {
  func session(lastSeenAt: Date = t0, reauthenticatedAt: Date? = nil) -> Session {
    Session(
      id: UUID(), userID: UUID(), tokenHash: Data(), kind: .normal, deviceLabel: "x",
      reauthenticatedAt: reauthenticatedAt, createdAt: t0, lastSeenAt: lastSeenAt,
      expiresAt: t0.addingTimeInterval(86400))
  }

  @Test("アイドル時間と絶対期限の両方を満たすときだけ有効")
  func active() {
    #expect(session().isActive(at: t0.addingTimeInterval(3599), idleLifetime: 3600))
    #expect(!session().isActive(at: t0.addingTimeInterval(3600), idleLifetime: 3600))
    let recent = session(lastSeenAt: t0.addingTimeInterval(86000))
    #expect(recent.isActive(at: t0.addingTimeInterval(86399), idleLifetime: 3600))
    #expect(!recent.isActive(at: t0.addingTimeInterval(86400), idleLifetime: 3600))
  }

  @Test("再認証の鮮度")
  func reauthenticated() {
    #expect(!session().isReauthenticated(at: t0, freshness: 300))
    let fresh = session(reauthenticatedAt: t0)
    #expect(fresh.isReauthenticated(at: t0.addingTimeInterval(299), freshness: 300))
    #expect(!fresh.isReauthenticated(at: t0.addingTimeInterval(300), freshness: 300))
  }
}

@Suite("Passkey の署名カウンタ")
struct PasskeySignCountTests {
  func passkey(signCount: Int64) -> Passkey {
    Passkey(
      id: Data([1]), userID: UUID(), publicKey: Data(), alg: -7, signCount: signCount,
      aaguid: nil, transports: [], uvInitialized: true, backupEligible: true, backupState: true,
      createdAt: t0)
  }

  @Test(
    "カウンタが進まなければ異常（両方 0 は同期パスキーとして正常）",
    arguments: [
      (Int64(0), Int64(0), false),
      (0, 1, false),
      (5, 6, false),
      (5, 5, true),
      (5, 4, true),
      (5, 0, true),
    ])
  func anomaly(stored: Int64, new: Int64, expected: Bool) {
    #expect(passkey(signCount: stored).isSignCountAnomaly(newSignCount: new) == expected)
  }
}

@Suite("値の変換")
struct ValueTests {
  @Test("メールアドレスは前後の空白を除いて小文字にする")
  func normalizeEmail() {
    #expect(EmailAddress.normalize("  User@Example.COM\n") == "user@example.com")
  }

  @Test("base64url は往復でき、パディングを付けない")
  func base64URL() throws {
    for length in 0..<40 {
      let data = Data((0..<length).map { UInt8(($0 * 37 + 251) % 256) })
      let encoded = data.pkBase64URLEncodedString()
      #expect(!encoded.contains("="))
      #expect(!encoded.contains("+"))
      #expect(!encoded.contains("/"))
      #expect(Data(pkBase64URL: encoded) == data)
    }
    #expect(Data([0xfb, 0xff]).pkBase64URLEncodedString() == "-_8")
    #expect(Data(pkBase64URL: "!!") == nil)
  }

  @Test("AuthError は HTTP ステータスとコードを持つ")
  func authError() {
    #expect(AuthError.unauthenticated.statusCode == 401)
    #expect(AuthError.lastPasskey.statusCode == 409)
    #expect(AuthError.flowExpired.statusCode == 410)
    #expect(AuthError.rateLimited.code == "rate_limited")
    #expect(AuthError.invalidRequest("x").message == "x")
    #expect(AuthError.invalidRequest() == AuthError.invalidRequest())
  }
}

@Suite("AAGUIDCatalog")
struct AAGUIDCatalogTests {
  let aaguid = UUID(uuidString: "FBFC3007-154E-4ECC-8C0B-6E020557D7BD")!
  var catalog: AAGUIDCatalog {
    AAGUIDCatalog(entries: [
      "fbfc3007-154e-4ecc-8c0b-6e020557d7bd": AAGUIDCatalogEntry(
        name: "iCloud Keychain", iconDark: "d", iconLight: "l")
    ])
  }

  @Test("大文字小文字を問わず引ける")
  func lookup() {
    #expect(catalog.providerName(aaguid: aaguid) == "iCloud Keychain")
    #expect(catalog.icons(aaguid: aaguid).light == "l")
    #expect(catalog.icons(aaguid: aaguid).dark == "d")
  }

  @Test("ゼロ・未知・nil は名前なし")
  func unknown() {
    #expect(catalog.providerName(aaguid: nil) == nil)
    #expect(catalog.providerName(aaguid: UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0))) == nil)
    #expect(catalog.providerName(aaguid: UUID()) == nil)
    #expect(catalog.icons(aaguid: nil).light == nil)
  }

  @Test("エントリは JSON の icon_dark / icon_light を読む")
  func decode() throws {
    let json = #"{"name":"X","icon_dark":"d","icon_light":"l"}"#
    let entry = try JSONDecoder().decode(AAGUIDCatalogEntry.self, from: Data(json.utf8))
    #expect(entry == AAGUIDCatalogEntry(name: "X", iconDark: "d", iconLight: "l"))
  }
}
