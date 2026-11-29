public import Core
public import Foundation

/// `AuthStore` backed by Cloudflare D1.
///
/// D1 has no interactive transactions, so every multi-step write is a single atomic batch.
/// Preconditions that used to be `SELECT ... FOR UPDATE` checks are expressed as inserts into
/// `tx_guard` that violate a named CHECK constraint and abort the whole batch.
public struct D1AuthStore: AuthStore {
    private let db: any D1Executor

    public init(executor: any D1Executor) {
        self.db = executor
    }

    // MARK: Column lists

    private static let userColumns = "id, user_handle, email, created_at, recovered_at"
    private static let passkeyColumns = """
        id, user_id, public_key, alg, sign_count, sign_count_anomaly_at, aaguid, transports,
        uv_initialized, backup_eligible, backup_state, name, created_at, last_used_at
        """
    private static let sessionColumns = """
        id, user_id, token_hash, kind, flow_id, from_recovery, device_label,
        reauthenticated_at, created_at, last_seen_at, expires_at
        """
    private static let verificationColumns = """
        id, email, purpose, session_id, client, token_hash, code_hash, secret_hash,
        created_at, verified_at, verified_expires_at, consumed_at, invalidated_at, expires_at
        """
    private static let challengeColumns = "id, challenge, purpose, user_id, session_id, flow_id, user_handle, expires_at"
    static let maximumSessionsAfterRecovery = 20

    // MARK: Helpers

    private func query(_ sql: String, _ params: [D1Value] = []) async throws -> [D1Row] {
        try await db.batch([D1Statement(sql, params)]).first?.rows ?? []
    }

    private func execute(_ statements: [D1Statement]) async throws -> [D1Result] {
        try await db.batch(statements)
    }

    private static func guardStatement(_ reason: String, unless condition: String, _ params: [D1Value]) -> D1Statement {
        D1Statement("INSERT INTO tx_guard (reason) SELECT ? WHERE NOT (\(condition))", [.text(reason)] + params)
    }

    private static func pruneSessions(userID: UUID, keep: Int) -> D1Statement {
        D1Statement("""
            DELETE FROM sessions WHERE id IN (
                SELECT id FROM sessions WHERE user_id = ? ORDER BY last_seen_at DESC LIMIT -1 OFFSET ?
            )
            """, [.uuid(userID), .integer(Int64(keep))])
    }

    // MARK: Reads

    public func user(id: UUID) async throws -> User? {
        try await query("SELECT \(Self.userColumns) FROM users WHERE id = ?", [.uuid(id)]).first.map(decodeUser)
    }

    public func user(email: String) async throws -> User? {
        let normalized = SecurityUtils.normalizeEmail(email)
        return try await query("SELECT \(Self.userColumns) FROM users WHERE email = ?", [.text(normalized)]).first.map(decodeUser)
    }

    public func user(userHandle: Data) async throws -> User? {
        try await query("SELECT \(Self.userColumns) FROM users WHERE user_handle = ?", [.blob(userHandle)]).first.map(decodeUser)
    }

    public func passkey(credentialID: Data) async throws -> Passkey? {
        try await query("SELECT \(Self.passkeyColumns) FROM passkeys WHERE id = ?", [.blob(credentialID)]).first.map(decodePasskey)
    }

    public func passkeys(userID: UUID) async throws -> [Passkey] {
        try await query("SELECT \(Self.passkeyColumns) FROM passkeys WHERE user_id = ? ORDER BY created_at", [.uuid(userID)]).map(decodePasskey)
    }

    public func session(tokenHash: Data) async throws -> Session? {
        try await query("SELECT \(Self.sessionColumns) FROM sessions WHERE token_hash = ?", [.blob(tokenHash)]).first.map(decodeSession)
    }

    public func session(id: UUID) async throws -> Session? {
        try await query("SELECT \(Self.sessionColumns) FROM sessions WHERE id = ?", [.uuid(id)]).first.map(decodeSession)
    }

    public func sessions(userID: UUID) async throws -> [Session] {
        try await query("SELECT \(Self.sessionColumns) FROM sessions WHERE user_id = ? ORDER BY created_at", [.uuid(userID)]).map(decodeSession)
    }

    public func emailVerification(id: UUID) async throws -> EmailVerification? {
        try await query("SELECT \(Self.verificationColumns) FROM email_verifications WHERE id = ?", [.uuid(id)])
            .first.map(decodeEmailVerification)
    }

    public func emailVerification(secretHash: Data) async throws -> EmailVerification? {
        try await query("SELECT \(Self.verificationColumns) FROM email_verifications WHERE secret_hash = ?", [.blob(secretHash)])
            .first.map(decodeEmailVerification)
    }

    public func latestEmailVerificationCreatedAt(email: String, purpose: VerificationPurpose) async throws -> Date? {
        let normalized = SecurityUtils.normalizeEmail(email)
        let rows = try await query(
            "SELECT max(created_at) AS latest FROM email_verifications WHERE email = ? AND purpose = ?",
            [.text(normalized), .text(purpose.rawValue)]
        )
        return try rows.first?.optionalDate("latest")
    }

    // MARK: Email verification writes

    public func invalidateActiveEmailVerifications(email: String, purpose: VerificationPurpose, at: Date) async throws {
        _ = try await query("""
            UPDATE email_verifications SET invalidated_at = ?
            WHERE email = ? AND purpose = ? AND consumed_at IS NULL AND invalidated_at IS NULL
            """, [.date(at), .text(SecurityUtils.normalizeEmail(email)), .text(purpose.rawValue)])
    }

    public func invalidateActiveEmailVerifications(email: String, at: Date) async throws {
        _ = try await query("""
            UPDATE email_verifications SET invalidated_at = ?
            WHERE email = ? AND consumed_at IS NULL AND invalidated_at IS NULL
            """, [.date(at), .text(SecurityUtils.normalizeEmail(email))])
    }

    public func createEmailVerification(_ v: EmailVerification) async throws {
        _ = try await query("""
            INSERT INTO email_verifications (\(Self.verificationColumns))
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [
                .uuid(v.id), .text(v.email), .text(v.purpose.rawValue), .uuid(v.sessionID), .text(v.client.rawValue),
                .blob(v.tokenHash), .blob(v.codeHash), .blob(v.secretHash), .date(v.createdAt), .date(v.verifiedAt),
                .date(v.verifiedExpiresAt), .date(v.consumedAt), .date(v.invalidatedAt), .date(v.expiresAt),
            ])
    }

    public func markEmailVerificationVerified(id: UUID, verifiedAt: Date, verifiedExpiresAt: Date) async throws {
        _ = try await query("""
            UPDATE email_verifications SET verified_at = ?, verified_expires_at = ?
            WHERE id = ? AND consumed_at IS NULL AND invalidated_at IS NULL
            """, [.date(verifiedAt), .date(verifiedExpiresAt), .uuid(id)])
    }

    public func consumeFlowAndCreateRecoverySession(flowID: UUID, session: Session, consumedAt: Date) async throws -> Bool {
        do {
            _ = try await execute([
                D1Statement("""
                    UPDATE email_verifications SET consumed_at = ?
                    WHERE id = ? AND verified_at IS NULL AND consumed_at IS NULL AND invalidated_at IS NULL AND expires_at > ?
                    """, [.date(consumedAt), .uuid(flowID), .date(consumedAt)]),
                Self.guardStatement("flow_unavailable", unless: "changes() > 0", []),
                insertSession(session),
                Self.pruneSessions(userID: session.userID, keep: Self.maximumSessionsAfterRecovery),
            ])
            return true
        } catch let error as D1Error where error.guardReason == "flow_unavailable" {
            return false
        }
    }

    public func changeEmailConsumingFlow(flowID: UUID, userID: UUID, newEmail: String, sessionID: UUID, newTokenHash: Data, at: Date) async throws -> EmailChangeStoreResult {
        do {
            _ = try await execute([
                Self.guardStatement("flow_unavailable", unless: """
                    EXISTS (SELECT 1 FROM email_verifications WHERE id = ? AND verified_at IS NULL
                            AND consumed_at IS NULL AND invalidated_at IS NULL AND expires_at > ?)
                    """, [.uuid(flowID), .date(at)]),
                Self.guardStatement("session_unavailable", unless: "EXISTS (SELECT 1 FROM sessions WHERE id = ? AND user_id = ?)",
                                    [.uuid(sessionID), .uuid(userID)]),
                Self.guardStatement("email_taken", unless: "NOT EXISTS (SELECT 1 FROM users WHERE email = ? AND id <> ?)",
                                    [.text(newEmail), .uuid(userID)]),
                D1Statement("UPDATE users SET email = ? WHERE id = ?", [.text(newEmail), .uuid(userID)]),
                D1Statement("UPDATE email_verifications SET consumed_at = ? WHERE id = ?", [.date(at), .uuid(flowID)]),
                D1Statement("UPDATE sessions SET token_hash = ? WHERE id = ?", [.blob(newTokenHash), .uuid(sessionID)]),
                D1Statement("DELETE FROM sessions WHERE user_id = ? AND id <> ?", [.uuid(userID), .uuid(sessionID)]),
            ])
            return .success
        } catch let error as D1Error {
            switch error.guardReason {
            case "flow_unavailable": return .flowUnavailable
            case "session_unavailable": return .sessionUnavailable
            case "email_taken": return .emailTaken
            default:
                if error.isUniqueViolation(on: "users.email") { return .emailTaken }
                throw error
            }
        }
    }

    // MARK: Challenges

    public func insertChallenge(_ c: WebAuthnChallenge) async throws {
        _ = try await query("INSERT INTO webauthn_challenges (\(Self.challengeColumns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", [
            .uuid(c.id), .blob(c.challenge), .text(c.purpose.rawValue), .uuid(c.userID),
            .uuid(c.sessionID), .uuid(c.flowID), .data(c.userHandle), .date(c.expiresAt),
        ])
    }

    public func consumeChallenge(_ challenge: Data) async throws -> WebAuthnChallenge? {
        try await query(
            "DELETE FROM webauthn_challenges WHERE challenge = ? AND expires_at > ? RETURNING \(Self.challengeColumns)",
            [.blob(challenge), .date(Date())]
        ).first.map(decodeChallenge)
    }

    // MARK: Sessions

    public func createSession(_ session: Session, maximumPerUser: Int) async throws {
        _ = try await execute([insertSession(session), Self.pruneSessions(userID: session.userID, keep: maximumPerUser)])
    }

    public func rotateSessionToken(sessionID: UUID, newTokenHash: Data, reauthenticatedAt: Date?) async throws -> Session? {
        try await query("""
            UPDATE sessions SET token_hash = ?, reauthenticated_at = COALESCE(?, reauthenticated_at)
            WHERE id = ? RETURNING \(Self.sessionColumns)
            """, [.blob(newTokenHash), .date(reauthenticatedAt), .uuid(sessionID)]).first.map(decodeSession)
    }

    public func touchSession(sessionID: UUID, at: Date) async throws {
        _ = try await query("UPDATE sessions SET last_seen_at = ? WHERE id = ?", [.date(at), .uuid(sessionID)])
    }

    public func deleteSession(id: UUID) async throws {
        _ = try await query("DELETE FROM sessions WHERE id = ?", [.uuid(id)])
    }

    public func deleteSessions(userID: UUID, except sessionID: UUID?) async throws {
        _ = try await query("DELETE FROM sessions WHERE user_id = ? AND id IS NOT ?", [.uuid(userID), .uuid(sessionID)])
    }

    // MARK: Users and passkeys

    public func createUserWithPasskeyAndSession(user: User, passkey: Passkey, session: Session, consumeFlowID: UUID, consumedAt: Date) async throws -> StoreWriteResult {
        do {
            _ = try await execute([
                Self.guardStatement("flow_unavailable", unless: """
                    EXISTS (SELECT 1 FROM email_verifications WHERE id = ? AND verified_at IS NOT NULL
                            AND consumed_at IS NULL AND invalidated_at IS NULL AND verified_expires_at > ?)
                    """, [.uuid(consumeFlowID), .date(consumedAt)]),
                Self.guardStatement("email_taken", unless: "NOT EXISTS (SELECT 1 FROM users WHERE email = ?)", [.text(user.email)]),
                Self.guardStatement("credential_exists", unless: "NOT EXISTS (SELECT 1 FROM passkeys WHERE id = ?)", [.blob(passkey.id)]),
                D1Statement("INSERT INTO users (\(Self.userColumns)) VALUES (?, ?, ?, ?, ?)", [
                    .uuid(user.id), .blob(user.userHandle), .text(user.email), .date(user.createdAt), .date(user.recoveredAt),
                ]),
                insertPasskey(passkey),
                insertSession(session),
                D1Statement("UPDATE email_verifications SET consumed_at = ? WHERE id = ?", [.date(consumedAt), .uuid(consumeFlowID)]),
            ])
            return .success
        } catch let error as D1Error {
            switch error.guardReason {
            case "flow_unavailable": return .flowUnavailable
            case "email_taken": return .emailTaken
            case "credential_exists": return .credentialExists
            default:
                if error.isUniqueViolation(on: "users.email") { return .emailTaken }
                if error.isUniqueViolation(on: "passkeys.id") { return .credentialExists }
                if error.isUniqueViolation() { return .emailTaken }
                throw error
            }
        }
    }

    public func addPasskey(_ passkey: Passkey) async throws -> StoreWriteResult {
        do {
            _ = try await execute([insertPasskey(passkey)])
            return .success
        } catch let error as D1Error where error.isUniqueViolation() {
            return .credentialExists
        }
    }

    public func completeRecovery(passkey: Passkey, recoverySessionID: UUID, newSession: Session, recoveredAt: Date) async throws -> StoreWriteResult {
        do {
            _ = try await execute([
                Self.guardStatement("credential_exists", unless: "NOT EXISTS (SELECT 1 FROM passkeys WHERE id = ?)", [.blob(passkey.id)]),
                Self.guardStatement("flow_unavailable", unless: "EXISTS (SELECT 1 FROM sessions WHERE id = ? AND user_id = ? AND kind = 'recovery')",
                                    [.uuid(recoverySessionID), .uuid(passkey.userID)]),
                insertPasskey(passkey),
                D1Statement("UPDATE users SET recovered_at = ? WHERE id = ?", [.date(recoveredAt), .uuid(passkey.userID)]),
                D1Statement("DELETE FROM sessions WHERE user_id = ?", [.uuid(passkey.userID)]),
                insertSession(newSession),
            ])
            return .success
        } catch let error as D1Error {
            switch error.guardReason {
            case "credential_exists": return .credentialExists
            case "flow_unavailable": return .flowUnavailable
            default:
                if error.isUniqueViolation() { return .credentialExists }
                throw error
            }
        }
    }

    public func updatePasskeyAuthentication(credentialID: Data, newSignCount: Int64, signCountAnomalyAt: Date?, backupState: Bool, lastUsedAt: Date) async throws {
        _ = try await query("""
            UPDATE passkeys
            SET sign_count = max(sign_count, ?),
                sign_count_anomaly_at = COALESCE(?, sign_count_anomaly_at),
                backup_state = ?,
                uv_initialized = 1,
                last_used_at = ?
            WHERE id = ?
            """, [.integer(newSignCount), .date(signCountAnomalyAt), .bool(backupState), .date(lastUsedAt), .blob(credentialID)])
    }

    public func renamePasskey(userID: UUID, credentialID: Data, name: String?) async throws -> Passkey? {
        try await query(
            "UPDATE passkeys SET name = ? WHERE id = ? AND user_id = ? RETURNING \(Self.passkeyColumns)",
            [.string(name), .blob(credentialID), .uuid(userID)]
        ).first.map(decodePasskey)
    }

    public func deletePasskeyIfNotLast(userID: UUID, credentialID: Data) async throws -> PasskeyDeletionResult {
        let results = try await execute([
            D1Statement("""
                DELETE FROM passkeys
                WHERE id = ? AND user_id = ? AND (SELECT count(*) FROM passkeys WHERE user_id = ?) > 1
                RETURNING id
                """, [.blob(credentialID), .uuid(userID), .uuid(userID)]),
            D1Statement("SELECT id, (id = ?) AS target FROM passkeys WHERE user_id = ?", [.blob(credentialID), .uuid(userID)]),
        ])
        let remaining = results[1].rows
        if !results[0].rows.isEmpty {
            return .deleted(remainingCredentialIDs: try remaining.map { try $0.data("id") })
        }
        return try remaining.contains { try $0.bool("target") } ? .lastPasskey : .notFound
    }

    public func setRecoveredAt(userID: UUID, at: Date) async throws {
        _ = try await query("UPDATE users SET recovered_at = ? WHERE id = ?", [.date(at), .uuid(userID)])
    }

    public func deleteUser(userID: UUID) async throws {
        _ = try await execute([
            D1Statement("DELETE FROM email_verifications WHERE email = (SELECT email FROM users WHERE id = ?)", [.uuid(userID)]),
            D1Statement("DELETE FROM users WHERE id = ?", [.uuid(userID)]),
        ])
    }

    // MARK: Rate limiting and cleanup

    public func incrementRateLimit(key: String, windowStart: Date) async throws -> Int {
        let rows = try await query("""
            INSERT INTO rate_limit_counters (key, window_start, count) VALUES (?, ?, 1)
            ON CONFLICT (key, window_start) DO UPDATE SET count = count + 1
            RETURNING count
            """, [.text(key), .date(windowStart)])
        return Int(try rows.first?.int("count") ?? 0)
    }

    public func cleanupExpired(now: Date, idleBefore: Date, rateLimitWindowBefore: Date) async throws -> CleanupCounts {
        let results = try await execute([
            D1Statement("DELETE FROM webauthn_challenges WHERE expires_at <= ?", [.date(now)]),
            D1Statement("""
                DELETE FROM email_verifications
                WHERE consumed_at IS NOT NULL OR invalidated_at IS NOT NULL OR COALESCE(verified_expires_at, expires_at) <= ?
                """, [.date(now)]),
            D1Statement("DELETE FROM sessions WHERE expires_at <= ? OR last_seen_at <= ?", [.date(now), .date(idleBefore)]),
            D1Statement("DELETE FROM rate_limit_counters WHERE window_start <= ?", [.date(rateLimitWindowBefore)]),
        ])
        return CleanupCounts(
            challenges: results[0].changes,
            emailVerifications: results[1].changes,
            sessions: results[2].changes,
            rateLimitCounters: results[3].changes
        )
    }

    // MARK: Inserts

    private func insertPasskey(_ p: Passkey) -> D1Statement {
        let transports = (try? JSONEncoder().encode(p.transports)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return D1Statement("INSERT INTO passkeys (\(Self.passkeyColumns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", [
            .blob(p.id), .uuid(p.userID), .blob(p.publicKey), .integer(Int64(p.alg)), .integer(p.signCount),
            .date(p.signCountAnomalyAt), .uuid(p.aaguid), .text(transports), .bool(p.uvInitialized),
            .bool(p.backupEligible), .bool(p.backupState), .string(p.name), .date(p.createdAt), .date(p.lastUsedAt),
        ])
    }

    private func insertSession(_ s: Session) -> D1Statement {
        D1Statement("INSERT INTO sessions (\(Self.sessionColumns)) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", [
            .uuid(s.id), .uuid(s.userID), .blob(s.tokenHash), .text(s.kind.rawValue), .uuid(s.flowID),
            .bool(s.fromRecovery), .text(s.deviceLabel), .date(s.reauthenticatedAt), .date(s.createdAt),
            .date(s.lastSeenAt), .date(s.expiresAt),
        ])
    }

    // MARK: Decoding

    private func decodeUser(_ row: D1Row) throws -> User {
        User(
            id: try row.uuid("id"),
            userHandle: try row.data("user_handle"),
            email: try row.string("email"),
            createdAt: try row.date("created_at"),
            recoveredAt: try row.optionalDate("recovered_at")
        )
    }

    private func decodePasskey(_ row: D1Row) throws -> Passkey {
        let transportsJSON = try row.string("transports")
        let transports = (try? JSONDecoder().decode([String].self, from: Data(transportsJSON.utf8))) ?? []
        return Passkey(
            id: try row.data("id"),
            userID: try row.uuid("user_id"),
            publicKey: try row.data("public_key"),
            alg: Int(try row.int("alg")),
            signCount: try row.int("sign_count"),
            signCountAnomalyAt: try row.optionalDate("sign_count_anomaly_at"),
            aaguid: try row.optionalUUID("aaguid"),
            transports: transports,
            uvInitialized: try row.bool("uv_initialized"),
            backupEligible: try row.bool("backup_eligible"),
            backupState: try row.bool("backup_state"),
            name: try row.optionalString("name"),
            createdAt: try row.date("created_at"),
            lastUsedAt: try row.optionalDate("last_used_at")
        )
    }

    private func decodeSession(_ row: D1Row) throws -> Session {
        Session(
            id: try row.uuid("id"),
            userID: try row.uuid("user_id"),
            tokenHash: try row.data("token_hash"),
            kind: SessionKind(rawValue: try row.string("kind")) ?? .normal,
            flowID: try row.optionalUUID("flow_id"),
            fromRecovery: try row.bool("from_recovery"),
            deviceLabel: try row.string("device_label"),
            reauthenticatedAt: try row.optionalDate("reauthenticated_at"),
            createdAt: try row.date("created_at"),
            lastSeenAt: try row.date("last_seen_at"),
            expiresAt: try row.date("expires_at")
        )
    }

    private func decodeEmailVerification(_ row: D1Row) throws -> EmailVerification {
        EmailVerification(
            id: try row.uuid("id"),
            email: try row.string("email"),
            purpose: VerificationPurpose(rawValue: try row.string("purpose")) ?? .signup,
            sessionID: try row.optionalUUID("session_id"),
            client: ClientKind(rawValue: try row.string("client")) ?? .web,
            tokenHash: try row.data("token_hash"),
            codeHash: try row.data("code_hash"),
            secretHash: try row.data("secret_hash"),
            createdAt: try row.date("created_at"),
            verifiedAt: try row.optionalDate("verified_at"),
            verifiedExpiresAt: try row.optionalDate("verified_expires_at"),
            consumedAt: try row.optionalDate("consumed_at"),
            invalidatedAt: try row.optionalDate("invalidated_at"),
            expiresAt: try row.date("expires_at")
        )
    }

    private func decodeChallenge(_ row: D1Row) throws -> WebAuthnChallenge {
        WebAuthnChallenge(
            id: try row.uuid("id"),
            challenge: try row.data("challenge"),
            purpose: ChallengePurpose(rawValue: try row.string("purpose")) ?? .authentication,
            userID: try row.optionalUUID("user_id"),
            sessionID: try row.optionalUUID("session_id"),
            flowID: try row.optionalUUID("flow_id"),
            userHandle: try row.optionalData("user_handle"),
            expiresAt: try row.date("expires_at")
        )
    }
}
