import Application
import DataSource
import Domain
import Foundation
import Testing
import TestSupport

@testable import Infrastructure

/// 同じ契約を、テスト用の InMemory 実装と本番の D1 実装（SQLite で再現）の両方に課す
enum RepositoryKind: String, CaseIterable, CustomTestStringConvertible {
  case inMemory
  case d1

  var testDescription: String { rawValue }

  func make() throws -> any AuthRepository {
    switch self {
    case .inMemory: InMemoryAuthRepository()
    case .d1: D1AuthRepository(executor: try SQLiteD1Executor())
    }
  }
}

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

struct Fixtures {
  let repository: any AuthRepository

  func flow(
    email: String = "user@example.com", purpose: VerificationPurpose = .signup,
    sessionID: UUID? = nil, at now: Date = t0
  ) -> EmailVerification {
    EmailVerification(
      id: SecurityUtils.uuidv7(at: now), email: email, purpose: purpose, sessionID: sessionID,
      client: .web, tokenHash: SecurityUtils.randomBytes(count: 32),
      codeHash: SecurityUtils.randomBytes(count: 32),
      secretHash: SecurityUtils.randomBytes(count: 32), createdAt: now,
      expiresAt: now.addingTimeInterval(600))
  }

  func verifiedSignupFlow(email: String = "user@example.com") async throws -> EmailVerification {
    let flow = flow(email: email)
    try await repository.createEmailVerification(flow)
    try await repository.markEmailVerificationVerified(
      id: flow.id, verifiedAt: t0, verifiedExpiresAt: t0.addingTimeInterval(900))
    return flow
  }

  func user(email: String = "user@example.com") -> User {
    User(
      id: SecurityUtils.uuidv7(at: t0), userHandle: SecurityUtils.randomBytes(count: 64),
      email: email, createdAt: t0)
  }

  func passkey(userID: UUID) -> Passkey {
    Passkey(
      id: SecurityUtils.randomBytes(count: 32), userID: userID, publicKey: Data([1, 2, 3]),
      alg: -7, signCount: 0, aaguid: UUID(), transports: ["internal", "hybrid"],
      uvInitialized: true, backupEligible: true, backupState: true, createdAt: t0)
  }

  func session(userID: UUID, kind: SessionKind = .normal, lastSeenAt: Date = t0) -> Session {
    Session(
      id: SecurityUtils.uuidv7(at: t0), userID: userID,
      tokenHash: SecurityUtils.randomBytes(count: 32), kind: kind, deviceLabel: "test",
      reauthenticatedAt: nil, createdAt: t0, lastSeenAt: lastSeenAt,
      expiresAt: t0.addingTimeInterval(86400))
  }

  /// 新規登録を済ませたユーザー
  func seed(email: String = "user@example.com") async throws -> (User, Passkey, Session) {
    let flow = try await verifiedSignupFlow(email: email)
    let user = user(email: email)
    let passkey = passkey(userID: user.id)
    let session = session(userID: user.id)
    let result = try await repository.createUserWithPasskeyAndSession(
      user: user, passkey: passkey, session: session, consumeFlowID: flow.id, consumedAt: t0)
    #expect(result == .success)
    return (user, passkey, session)
  }
}

@Suite("AuthRepository の契約")
struct AuthRepositoryContractTests {
  @Test("新規登録でユーザー・パスキー・セッションが保存され、往復できる", arguments: RepositoryKind.allCases)
  func signupRoundTrip(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, passkey, session) = try await fixtures.seed()
    #expect(try await repository.user(id: user.id) == user)
    #expect(try await repository.user(email: "user@example.com") == user)
    #expect(try await repository.user(userHandle: user.userHandle) == user)
    #expect(try await repository.passkey(credentialID: passkey.id) == passkey)
    #expect(try await repository.passkeys(userID: user.id) == [passkey])
    #expect(try await repository.session(tokenHash: session.tokenHash) == session)
    #expect(try await repository.session(id: session.id) == session)
    #expect(try await repository.sessions(userID: user.id) == [session])
  }

  @Test("消費済みのフローでは登録できず、失敗した書き込みは何も残さない", arguments: RepositoryKind.allCases)
  func flowGuard(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let flow = try await fixtures.verifiedSignupFlow(email: "a@example.com")
    func attempt(_ email: String) async throws -> StoreWriteResult {
      let user = fixtures.user(email: email)
      return try await repository.createUserWithPasskeyAndSession(
        user: user, passkey: fixtures.passkey(userID: user.id),
        session: fixtures.session(userID: user.id), consumeFlowID: flow.id, consumedAt: t0)
    }
    #expect(try await attempt("a@example.com") == .success)
    #expect(try await attempt("b@example.com") == .flowUnavailable)
    #expect(try await repository.user(email: "b@example.com") == nil)
    #expect(try await repository.emailVerification(id: flow.id)?.status(at: t0) == .consumed)
  }

  @Test("同じアドレスは 2 人目を登録できない", arguments: RepositoryKind.allCases)
  func emailTaken(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    _ = try await fixtures.seed()
    let flow = try await fixtures.verifiedSignupFlow()
    let user = fixtures.user()
    let result = try await repository.createUserWithPasskeyAndSession(
      user: user, passkey: fixtures.passkey(userID: user.id),
      session: fixtures.session(userID: user.id), consumeFlowID: flow.id, consumedAt: t0)
    #expect(result == .emailTaken)
  }

  @Test("同じクレデンシャルは 2 度登録できない", arguments: RepositoryKind.allCases)
  func credentialExists(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, passkey, _) = try await fixtures.seed()
    #expect(try await repository.addPasskey(passkey) == .credentialExists)
    let second = fixtures.passkey(userID: user.id)
    #expect(try await repository.addPasskey(second) == .success)
    #expect(try await repository.passkeys(userID: user.id).count == 2)
  }

  @Test("チャレンジは一度だけ消費できる", arguments: RepositoryKind.allCases)
  func challenge(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let value = SecurityUtils.randomBytes(count: 32)
    let challenge = WebAuthnChallenge(
      id: SecurityUtils.uuidv7(at: t0), challenge: value, purpose: .authentication,
      expiresAt: t0.addingTimeInterval(300))
    try await repository.insertChallenge(challenge)
    let successes = await withTaskGroup(of: Bool.self) { group in
      for _ in 0..<20 {
        group.addTask { (try? await repository.consumeChallenge(value)) != nil }
      }
      var count = 0
      for await succeeded in group where succeeded { count += 1 }
      return count
    }
    #expect(successes == 1)
  }

  @Test("フローの検索・無効化・最新時刻", arguments: RepositoryKind.allCases)
  func emailVerifications(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let signup = fixtures.flow()
    let later = fixtures.flow(at: t0.addingTimeInterval(10))
    let recovery = fixtures.flow(purpose: .recovery)
    for flow in [signup, later, recovery] { try await repository.createEmailVerification(flow) }
    #expect(try await repository.emailVerification(secretHash: signup.secretHash) == signup)
    #expect(
      try await repository.latestEmailVerificationCreatedAt(
        email: "user@example.com", purpose: .signup) == later.createdAt)

    try await repository.invalidateActiveEmailVerifications(
      email: "user@example.com", purpose: .signup, at: t0)
    #expect(try await repository.emailVerification(id: signup.id)?.status(at: t0) == .expired)
    #expect(try await repository.emailVerification(id: recovery.id)?.status(at: t0) == .pending)

    try await repository.invalidateActiveEmailVerifications(email: "user@example.com", at: t0)
    #expect(try await repository.emailVerification(id: recovery.id)?.status(at: t0) == .expired)
  }

  @Test("再認証はフローを一度だけ消費し、トークンを入れ替える", arguments: RepositoryKind.allCases)
  func reauthentication(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, _, session) = try await fixtures.seed()
    let flow = fixtures.flow(email: user.email, purpose: .reauthentication, sessionID: session.id)
    try await repository.createEmailVerification(flow)
    let newHash = SecurityUtils.randomBytes(count: 32)
    let rotated = try await repository.consumeFlowAndReauthenticateSession(
      flowID: flow.id, sessionID: session.id, newTokenHash: newHash, at: t0)
    #expect(rotated?.tokenHash == newHash)
    #expect(rotated?.reauthenticatedAt == t0)
    #expect(try await repository.session(tokenHash: session.tokenHash) == nil)
    #expect(
      try await repository.consumeFlowAndReauthenticateSession(
        flowID: flow.id, sessionID: session.id, newTokenHash: SecurityUtils.randomBytes(count: 32),
        at: t0) == nil)
  }

  @Test("メールアドレス変更はフローを消費し、使用中のアドレスは拒否する", arguments: RepositoryKind.allCases)
  func emailChange(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, _, session) = try await fixtures.seed()
    _ = try await fixtures.seed(email: "taken@example.com")

    let taken = fixtures.flow(email: "taken@example.com", purpose: .emailChange, sessionID: session.id)
    try await repository.createEmailVerification(taken)
    #expect(
      try await repository.changeEmailConsumingFlow(
        flowID: taken.id, userID: user.id, newEmail: "taken@example.com", sessionID: session.id,
        newTokenHash: SecurityUtils.randomBytes(count: 32), at: t0) == .emailTaken)

    let flow = fixtures.flow(email: "new@example.com", purpose: .emailChange, sessionID: session.id)
    try await repository.createEmailVerification(flow)
    let newHash = SecurityUtils.randomBytes(count: 32)
    #expect(
      try await repository.changeEmailConsumingFlow(
        flowID: flow.id, userID: user.id, newEmail: "new@example.com", sessionID: session.id,
        newTokenHash: newHash, at: t0) == .success)
    #expect(try await repository.user(id: user.id)?.email == "new@example.com")
    #expect(try await repository.session(id: session.id)?.tokenHash == newHash)
    #expect(
      try await repository.changeEmailConsumingFlow(
        flowID: flow.id, userID: user.id, newEmail: "new@example.com", sessionID: session.id,
        newTokenHash: newHash, at: t0) == .flowUnavailable)
  }

  @Test("回復はフローを消費して回復セッションを作り、完了で全セッションを入れ替える", arguments: RepositoryKind.allCases)
  func recovery(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, oldPasskey, oldSession) = try await fixtures.seed()
    let flow = fixtures.flow(purpose: .recovery)
    try await repository.createEmailVerification(flow)
    let recoverySession = fixtures.session(userID: user.id, kind: .recovery)
    #expect(
      try await repository.consumeFlowAndCreateRecoverySession(
        flowID: flow.id, session: recoverySession, consumedAt: t0))
    #expect(
      try await !repository.consumeFlowAndCreateRecoverySession(
        flowID: flow.id, session: fixtures.session(userID: user.id, kind: .recovery),
        consumedAt: t0))

    let newPasskey = fixtures.passkey(userID: user.id)
    let newSession = fixtures.session(userID: user.id)
    #expect(
      try await repository.completeRecovery(
        passkey: newPasskey, recoverySessionID: recoverySession.id, newSession: newSession,
        recoveredAt: t0) == .success)
    #expect(Set(try await repository.passkeys(userID: user.id).map(\.id)) == [oldPasskey.id, newPasskey.id])
    #expect(try await repository.sessions(userID: user.id).map(\.id) == [newSession.id])
    #expect(try await repository.session(id: oldSession.id) == nil)
    #expect(try await repository.user(id: user.id)?.recoveredAt == t0)
  }

  @Test("認証結果の更新・名前の変更", arguments: RepositoryKind.allCases)
  func passkeyUpdates(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, passkey, _) = try await fixtures.seed()
    let later = t0.addingTimeInterval(60)
    try await repository.updatePasskeyAuthentication(
      credentialID: passkey.id, newSignCount: 5, signCountAnomalyAt: later, backupState: false,
      lastUsedAt: later)
    let updated = try #require(try await repository.passkey(credentialID: passkey.id))
    #expect(updated.signCount == 5)
    #expect(updated.signCountAnomalyAt == later)
    #expect(!updated.backupState)
    #expect(updated.lastUsedAt == later)

    #expect(try await repository.renamePasskey(userID: user.id, credentialID: passkey.id, name: "x")?.name == "x")
    #expect(try await repository.renamePasskey(userID: user.id, credentialID: passkey.id, name: nil)?.name == nil)
    #expect(try await repository.renamePasskey(userID: UUID(), credentialID: passkey.id, name: "y") == nil)
  }

  @Test("最後のパスキーは並行しても消せない", arguments: RepositoryKind.allCases)
  func lastPasskey(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, first, _) = try await fixtures.seed()
    let second = fixtures.passkey(userID: user.id)
    #expect(try await repository.addPasskey(second) == .success)
    let results = await withTaskGroup(of: PasskeyDeletionResult?.self) { group in
      for credential in [first.id, second.id] {
        group.addTask {
          try? await repository.deletePasskeyIfNotLast(userID: user.id, credentialID: credential)
        }
      }
      var collected: [PasskeyDeletionResult] = []
      for await result in group { if let result { collected.append(result) } }
      return collected
    }
    #expect(results.contains { if case .deleted = $0 { true } else { false } })
    #expect(results.contains(.lastPasskey))
    #expect(try await repository.passkeys(userID: user.id).count == 1)
    #expect(
      try await repository.deletePasskeyIfNotLast(userID: user.id, credentialID: Data([9]))
        == .notFound)
  }

  @Test("セッションは上限を超えると最後に使われたのが古いものから消える", arguments: RepositoryKind.allCases)
  func sessionPruning(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, _, first) = try await fixtures.seed()
    var created: [Session] = []
    for offset in 1...3 {
      let session = fixtures.session(
        userID: user.id, lastSeenAt: t0.addingTimeInterval(Double(offset)))
      try await repository.createSession(session, maximumPerUser: 3)
      created.append(session)
    }
    let remaining = Set(try await repository.sessions(userID: user.id).map(\.id))
    #expect(remaining == Set(created.map(\.id)))
    #expect(!remaining.contains(first.id))
  }

  @Test("セッションの更新・削除", arguments: RepositoryKind.allCases)
  func sessionLifecycle(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, _, first) = try await fixtures.seed()
    let second = fixtures.session(userID: user.id)
    let third = fixtures.session(userID: user.id)
    try await repository.createSession(second, maximumPerUser: 20)
    try await repository.createSession(third, maximumPerUser: 20)

    try await repository.touchSession(sessionID: first.id, at: t0.addingTimeInterval(100))
    #expect(try await repository.session(id: first.id)?.lastSeenAt == t0.addingTimeInterval(100))

    try await repository.deleteSession(id: third.id)
    #expect(try await repository.session(id: third.id) == nil)

    try await repository.deleteSessions(userID: user.id, except: first.id)
    #expect(try await repository.sessions(userID: user.id).map(\.id) == [first.id])
    try await repository.deleteSessions(userID: user.id, except: nil)
    #expect(try await repository.sessions(userID: user.id).isEmpty)
  }

  @Test("ユーザーを消すと関連データも消える", arguments: RepositoryKind.allCases)
  func deleteUser(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    let (user, passkey, session) = try await fixtures.seed()
    try await repository.setRecoveredAt(userID: user.id, at: t0)
    #expect(try await repository.user(id: user.id)?.recoveredAt == t0)
    try await repository.deleteUser(userID: user.id)
    #expect(try await repository.user(id: user.id) == nil)
    #expect(try await repository.passkey(credentialID: passkey.id) == nil)
    #expect(try await repository.session(id: session.id) == nil)
  }

  @Test("レート制限のカウンタは並行しても 1 ずつ増える", arguments: RepositoryKind.allCases)
  func rateLimit(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let window = SecurityUtils.hourWindowStart(for: t0)
    let values = await withTaskGroup(of: Int?.self) { group in
      for _ in 0..<50 {
        group.addTask { try? await repository.incrementRateLimit(key: "k", windowStart: window) }
      }
      var collected: [Int] = []
      for await value in group { if let value { collected.append(value) } }
      return collected
    }
    #expect(Set(values) == Set(1...50))
    #expect(
      try await repository.incrementRateLimit(key: "k", windowStart: window.addingTimeInterval(3600))
        == 1)
  }

  @Test("期限切れのレコードを掃除する", arguments: RepositoryKind.allCases)
  func cleanup(kind: RepositoryKind) async throws {
    let repository = try kind.make()
    let fixtures = Fixtures(repository: repository)
    _ = try await fixtures.seed()
    try await repository.createEmailVerification(fixtures.flow(email: "other@example.com"))
    try await repository.insertChallenge(
      WebAuthnChallenge(
        id: SecurityUtils.uuidv7(at: t0), challenge: SecurityUtils.randomBytes(count: 32),
        purpose: .authentication, expiresAt: t0.addingTimeInterval(300)))
    _ = try await repository.incrementRateLimit(key: "k", windowStart: t0)

    let later = t0.addingTimeInterval(86401)
    let counts = try await repository.cleanupExpired(
      now: later, idleBefore: later.addingTimeInterval(-3600),
      rateLimitWindowBefore: later.addingTimeInterval(-3600))
    #expect(counts.challenges == 1)
    #expect(counts.sessions == 1)
    #expect(counts.rateLimitCounters == 1)
    #expect(counts.emailVerifications >= 1)
  }
}
