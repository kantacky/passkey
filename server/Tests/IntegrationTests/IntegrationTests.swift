#if canImport(SQLite3)
  import Foundation
  import SQLite3
  import Testing
  @testable import Core
  @testable import Persistence

  /// Emulates D1 `batch()` on a local SQLite database: statements run sequentially in one transaction,
  /// and the database is single-writer, as D1 is.
  actor SQLiteD1Executor: D1Executor {
    private nonisolated(unsafe) let handle: OpaquePointer?

    init() throws {
      var db: OpaquePointer?
      guard sqlite3_open(":memory:", &db) == SQLITE_OK else { throw D1Error("open failed") }
      handle = db
      try Self.exec(db, "PRAGMA foreign_keys = ON")
      let migrations = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("migrations")
      for file in try FileManager.default.contentsOfDirectory(atPath: migrations.path).sorted()
      where file.hasSuffix(".sql") {
        try Self.exec(
          db, String(contentsOf: migrations.appendingPathComponent(file), encoding: .utf8))
      }
    }

    deinit { sqlite3_close(handle) }

    private func exec(_ sql: String) throws { try Self.exec(handle, sql) }

    private static func exec(_ handle: OpaquePointer?, _ sql: String) throws {
      guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
        throw D1Error(String(cString: sqlite3_errmsg(handle)))
      }
    }

    func batch(_ statements: [D1Statement]) async throws -> [D1Result] {
      try exec("BEGIN IMMEDIATE")
      do {
        let results = try statements.map(run)
        try exec("COMMIT")
        return results
      } catch {
        try? exec("ROLLBACK")
        throw error
      }
    }

    private func run(_ statement: D1Statement) throws -> D1Result {
      var stmt: OpaquePointer?
      guard sqlite3_prepare_v2(handle, statement.sql, -1, &stmt, nil) == SQLITE_OK else {
        throw D1Error(String(cString: sqlite3_errmsg(handle)))
      }
      defer { sqlite3_finalize(stmt) }
      let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
      for (index, value) in statement.params.enumerated() {
        let position = Int32(index + 1)
        switch value {
        case .null: sqlite3_bind_null(stmt, position)
        case .integer(let value): sqlite3_bind_int64(stmt, position, value)
        case .real(let value): sqlite3_bind_double(stmt, position, value)
        case .text(let value): sqlite3_bind_text(stmt, position, value, -1, transient)
        case .blob(let value):
          _ = value.withUnsafeBytes {
            sqlite3_bind_blob(stmt, position, $0.baseAddress, Int32(value.count), transient)
          }
        }
      }
      var rows: [D1Row] = []
      while true {
        let step = sqlite3_step(stmt)
        if step == SQLITE_DONE { break }
        guard step == SQLITE_ROW else { throw D1Error(String(cString: sqlite3_errmsg(handle))) }
        var row: D1Row = [:]
        for column in 0..<sqlite3_column_count(stmt) {
          let name = String(cString: sqlite3_column_name(stmt, column))
          switch sqlite3_column_type(stmt, column) {
          case SQLITE_INTEGER: row[name] = .integer(sqlite3_column_int64(stmt, column))
          case SQLITE_FLOAT: row[name] = .real(sqlite3_column_double(stmt, column))
          case SQLITE_TEXT: row[name] = .text(String(cString: sqlite3_column_text(stmt, column)))
          case SQLITE_BLOB:
            let count = Int(sqlite3_column_bytes(stmt, column))
            row[name] = .blob(
              count == 0 ? Data() : Data(bytes: sqlite3_column_blob(stmt, column), count: count))
          default: row[name] = .null
          }
        }
        rows.append(row)
      }
      let isQuery = statement.sql.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        .hasPrefix("SELECT")
      return D1Result(rows: rows, changes: isQuery ? 0 : Int(sqlite3_changes(handle)))
    }
  }

  @Suite("D1 store (SQLite emulation)")
  struct D1StoreIntegrationTests {
    private func makeStore() throws -> (D1AuthStore, SQLiteD1Executor) {
      let executor = try SQLiteD1Executor()
      return (D1AuthStore(executor: executor), executor)
    }

    private func insertUser(_ executor: SQLiteD1Executor, email: String, now: Date) async throws
      -> User
    {
      let user = User(
        id: SecurityUtils.uuidv7(at: now), userHandle: SecurityUtils.randomBytes(count: 64),
        email: email, createdAt: now)
      _ = try await executor.batch([
        D1Statement(
          "INSERT INTO users (id, user_handle, email, created_at) VALUES (?, ?, ?, ?)",
          [.uuid(user.id), .blob(user.userHandle), .text(user.email), .date(user.createdAt)]
        )
      ])
      return user
    }

    private func passkey(userID: UUID, now: Date) -> Passkey {
      Passkey(
        id: SecurityUtils.randomBytes(count: 32), userID: userID, publicKey: Data([1]), alg: -7,
        signCount: 0,
        aaguid: UUID(), transports: ["internal", "hybrid"], uvInitialized: true,
        backupEligible: true, backupState: true,
        createdAt: now
      )
    }

    private func session(userID: UUID, now: Date, kind: SessionKind = .normal) -> Session {
      Session(
        id: SecurityUtils.uuidv7(), userID: userID, tokenHash: SecurityUtils.randomBytes(count: 32),
        kind: kind, deviceLabel: "test", reauthenticatedAt: now,
        createdAt: now, lastSeenAt: now, expiresAt: now.addingTimeInterval(86400)
      )
    }

    private func verifiedSignupFlow(_ executor: SQLiteD1Executor, email: String, now: Date)
      async throws -> UUID
    {
      let id = SecurityUtils.uuidv7()
      _ = try await executor.batch([
        D1Statement(
          """
          INSERT INTO email_verifications (id, email, purpose, client, token_hash, code_hash, secret_hash,
              created_at, verified_at, verified_expires_at, expires_at)
          VALUES (?, ?, 'signup', 'web', ?, ?, ?, ?, ?, ?, ?)
          """,
          [
            .uuid(id), .text(email), .blob(SecurityUtils.randomBytes(count: 32)),
            .blob(SecurityUtils.randomBytes(count: 32)),
            .blob(SecurityUtils.randomBytes(count: 32)), .date(now), .date(now),
            .date(now.addingTimeInterval(900)),
            .date(now.addingTimeInterval(600)),
          ])
      ])
      return id
    }

    @Test("passkey round-trips through the schema")
    func passkeyRoundTrip() async throws {
      let (store, executor) = try makeStore()
      let now = Date(timeIntervalSince1970: 1_800_000_000.123)
      let user = try await insertUser(executor, email: "roundtrip@example.com", now: now)
      let credential = passkey(userID: user.id, now: now)
      #expect(try await store.addPasskey(credential) == .success)
      #expect(try await store.addPasskey(credential) == .credentialExists)
      #expect(try await store.passkey(credentialID: credential.id) == credential)
      #expect(try await store.user(email: "RoundTrip@Example.com")?.id == user.id)
    }

    @Test("challenge consumption is atomic under concurrency")
    func challengeAtomicConsumption() async throws {
      let (store, _) = try makeStore()
      let challenge = SecurityUtils.randomBytes(count: 32)
      try await store.insertChallenge(
        WebAuthnChallenge(
          id: SecurityUtils.uuidv7(), challenge: challenge, purpose: .authentication,
          expiresAt: Date().addingTimeInterval(300)
        ))
      let successes = await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<20 { group.addTask { (try? await store.consumeChallenge(challenge)) != nil } }
        var count = 0
        for await succeeded in group where succeeded { count += 1 }
        return count
      }
      #expect(successes == 1)
    }

    @Test("concurrent signup cannot duplicate an email")
    func emailTakenRace() async throws {
      let (store, executor) = try makeStore()
      let now = Date()
      let email = "race@example.com"
      let flowIDs = [
        try await verifiedSignupFlow(executor, email: email, now: now),
        try await verifiedSignupFlow(executor, email: email, now: now),
      ]
      let results = try await withThrowingTaskGroup(of: StoreWriteResult.self) { group in
        for flowID in flowIDs {
          group.addTask {
            let user = User(
              id: SecurityUtils.uuidv7(), userHandle: SecurityUtils.randomBytes(count: 64),
              email: email, createdAt: now)
            return try await store.createUserWithPasskeyAndSession(
              user: user, passkey: passkey(userID: user.id, now: now),
              session: session(userID: user.id, now: now),
              consumeFlowID: flowID, consumedAt: Date()
            )
          }
        }
        var collected: [StoreWriteResult] = []
        for try await result in group { collected.append(result) }
        return collected
      }
      #expect(results.sorted { "\($0)" < "\($1)" } == [.emailTaken, .success])
    }

    @Test("a consumed signup flow cannot be reused and the failed batch leaves no rows")
    func flowGuardRollsBack() async throws {
      let (store, executor) = try makeStore()
      let now = Date()
      let flowID = try await verifiedSignupFlow(executor, email: "a@example.com", now: now)
      func attempt(_ email: String) async throws -> StoreWriteResult {
        let user = User(
          id: SecurityUtils.uuidv7(), userHandle: SecurityUtils.randomBytes(count: 64),
          email: email, createdAt: now)
        return try await store.createUserWithPasskeyAndSession(
          user: user, passkey: passkey(userID: user.id, now: now),
          session: session(userID: user.id, now: now),
          consumeFlowID: flowID, consumedAt: Date()
        )
      }
      #expect(try await attempt("a@example.com") == .success)
      #expect(try await attempt("b@example.com") == .flowUnavailable)
      #expect(try await store.user(email: "b@example.com") == nil)
    }

    @Test("rate limit counter increments exactly once per concurrent caller")
    func rateLimitCounterConcurrency() async throws {
      let (store, _) = try makeStore()
      let window = SecurityUtils.hourWindowStart(for: Date())
      let values = await withTaskGroup(of: Int?.self) { group in
        for _ in 0..<50 {
          group.addTask { try? await store.incrementRateLimit(key: "test", windowStart: window) }
        }
        var collected: [Int] = []
        for await value in group { if let value { collected.append(value) } }
        return collected
      }
      #expect(Set(values) == Set(1...50))
    }

    @Test("concurrent deletion cannot remove the last passkey")
    func concurrentLastPasskeyDeletion() async throws {
      let (store, executor) = try makeStore()
      let now = Date()
      let user = try await insertUser(executor, email: "concurrent@example.com", now: now)
      let first = passkey(userID: user.id, now: now)
      let second = passkey(userID: user.id, now: now)
      #expect(try await store.addPasskey(first) == .success)
      #expect(try await store.addPasskey(second) == .success)
      let results = await withTaskGroup(of: PasskeyDeletionResult?.self) { group in
        for credential in [first.id, second.id] {
          group.addTask {
            try? await store.deletePasskeyIfNotLast(userID: user.id, credentialID: credential)
          }
        }
        var collected: [PasskeyDeletionResult] = []
        for await result in group { if let result { collected.append(result) } }
        return collected
      }
      #expect(results.contains { if case .deleted = $0 { true } else { false } })
      #expect(results.contains(.lastPasskey))
      #expect(try await store.passkeys(userID: user.id).count == 1)
      #expect(
        try await store.deletePasskeyIfNotLast(userID: user.id, credentialID: Data([9]))
          == .notFound)
    }

    @Test("email reauthentication consumes the flow once and rotates the session token")
    func emailReauthenticationStore() async throws {
      let (store, executor) = try makeStore()
      let now = Date(timeIntervalSince1970: 1_800_000_000)
      let user = try await insertUser(executor, email: "reauth@example.com", now: now)
      var current = session(userID: user.id, now: now)
      current.reauthenticatedAt = nil
      try await store.createSession(current, maximumPerUser: 20)
      let flow = EmailVerification(
        id: SecurityUtils.uuidv7(), email: user.email, purpose: .reauthentication,
        sessionID: current.id, client: .web, tokenHash: SecurityUtils.randomBytes(count: 32),
        codeHash: SecurityUtils.randomBytes(count: 32),
        secretHash: SecurityUtils.randomBytes(count: 32), createdAt: now,
        expiresAt: now.addingTimeInterval(600))
      try await store.createEmailVerification(flow)

      let newHash = SecurityUtils.randomBytes(count: 32)
      let rotated = try await store.consumeFlowAndReauthenticateSession(
        flowID: flow.id, sessionID: current.id, newTokenHash: newHash, at: now)
      #expect(rotated?.tokenHash == newHash)
      #expect(rotated?.reauthenticatedAt == now)
      #expect(try await store.emailVerification(id: flow.id)?.status(at: now) == .consumed)
      #expect(
        try await store.consumeFlowAndReauthenticateSession(
          flowID: flow.id, sessionID: current.id,
          newTokenHash: SecurityUtils.randomBytes(count: 32),
          at: now) == nil)
      #expect(try await store.session(id: current.id)?.tokenHash == newHash)
    }

    @Test("session creation prunes the least recently seen sessions")
    func sessionPruning() async throws {
      let (store, executor) = try makeStore()
      let now = Date()
      let user = try await insertUser(executor, email: "sessions@example.com", now: now)
      for offset in 0..<4 {
        var s = session(userID: user.id, now: now)
        s.lastSeenAt = now.addingTimeInterval(Double(offset))
        try await store.createSession(s, maximumPerUser: 3)
      }
      #expect(try await store.sessions(userID: user.id).count == 3)
      let counts = try await store.cleanupExpired(
        now: now.addingTimeInterval(86401), idleBefore: now, rateLimitWindowBefore: now)
      #expect(counts.sessions == 3)
    }
  }
#endif
