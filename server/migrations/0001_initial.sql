-- D1 (SQLite) schema. Timestamps are INTEGER Unix milliseconds, UUIDs are lowercase TEXT,
-- booleans are INTEGER 0/1, binary values are BLOB.

CREATE TABLE users (
    id TEXT PRIMARY KEY,
    user_handle BLOB NOT NULL UNIQUE CHECK (length(user_handle) = 64),
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    created_at INTEGER NOT NULL,
    recovered_at INTEGER
);

CREATE TABLE email_verifications (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL COLLATE NOCASE,
    purpose TEXT NOT NULL CHECK (purpose IN ('signup', 'recovery', 'email_change')),
    session_id TEXT REFERENCES sessions(id) ON DELETE CASCADE,
    client TEXT NOT NULL CHECK (client IN ('web', 'ios')),
    token_hash BLOB NOT NULL UNIQUE,
    code_hash BLOB NOT NULL,
    secret_hash BLOB NOT NULL,
    created_at INTEGER NOT NULL,
    verified_at INTEGER,
    verified_expires_at INTEGER,
    consumed_at INTEGER,
    invalidated_at INTEGER,
    expires_at INTEGER NOT NULL
);

CREATE TABLE sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash BLOB NOT NULL UNIQUE,
    kind TEXT NOT NULL CHECK (kind IN ('normal', 'recovery')),
    flow_id TEXT REFERENCES email_verifications(id) ON DELETE SET NULL,
    from_recovery INTEGER NOT NULL DEFAULT 0 CHECK (from_recovery IN (0, 1)),
    device_label TEXT NOT NULL,
    reauthenticated_at INTEGER,
    created_at INTEGER NOT NULL,
    last_seen_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL
);

CREATE TABLE passkeys (
    id BLOB PRIMARY KEY CHECK (length(id) BETWEEN 1 AND 1023),
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    public_key BLOB NOT NULL,
    alg INTEGER NOT NULL,
    sign_count INTEGER NOT NULL DEFAULT 0,
    sign_count_anomaly_at INTEGER,
    aaguid TEXT,
    transports TEXT NOT NULL DEFAULT '[]',
    uv_initialized INTEGER NOT NULL CHECK (uv_initialized IN (0, 1)),
    backup_eligible INTEGER NOT NULL CHECK (backup_eligible IN (0, 1)),
    backup_state INTEGER NOT NULL CHECK (backup_state IN (0, 1)),
    name TEXT CHECK (name IS NULL OR length(name) BETWEEN 1 AND 64),
    created_at INTEGER NOT NULL,
    last_used_at INTEGER
);

CREATE TABLE webauthn_challenges (
    id TEXT PRIMARY KEY,
    challenge BLOB NOT NULL UNIQUE,
    purpose TEXT NOT NULL CHECK (purpose IN ('signup', 'add_passkey', 'recovery', 'authentication', 'reauthentication')),
    user_id TEXT REFERENCES users(id) ON DELETE CASCADE,
    session_id TEXT REFERENCES sessions(id) ON DELETE CASCADE,
    flow_id TEXT REFERENCES email_verifications(id) ON DELETE CASCADE,
    user_handle BLOB,
    expires_at INTEGER NOT NULL,
    CHECK (
        (purpose = 'signup' AND flow_id IS NOT NULL AND user_handle IS NOT NULL)
        OR (purpose IN ('add_passkey', 'recovery', 'reauthentication') AND session_id IS NOT NULL AND user_id IS NOT NULL)
        OR (purpose = 'authentication' AND user_id IS NULL AND session_id IS NULL AND flow_id IS NULL)
    )
);

CREATE TABLE rate_limit_counters (
    key TEXT NOT NULL,
    window_start INTEGER NOT NULL,
    count INTEGER NOT NULL CHECK (count >= 0),
    PRIMARY KEY (key, window_start)
);

-- D1 has no interactive transactions. A batch aborts (and rolls back) when it inserts a row here;
-- the failing constraint name tells the server which precondition did not hold. No row is ever stored.
CREATE TABLE tx_guard (
    reason TEXT NOT NULL,
    CONSTRAINT flow_unavailable CHECK (reason <> 'flow_unavailable'),
    CONSTRAINT session_unavailable CHECK (reason <> 'session_unavailable'),
    CONSTRAINT email_taken CHECK (reason <> 'email_taken'),
    CONSTRAINT credential_exists CHECK (reason <> 'credential_exists')
);

CREATE INDEX passkeys_user_id_idx ON passkeys(user_id);
CREATE INDEX email_verifications_email_idx ON email_verifications(email);
CREATE INDEX email_verifications_secret_hash_idx ON email_verifications(secret_hash);
CREATE INDEX email_verifications_session_id_idx ON email_verifications(session_id);
CREATE INDEX sessions_user_id_idx ON sessions(user_id, last_seen_at);
CREATE INDEX sessions_expiry_idx ON sessions(expires_at, last_seen_at);
CREATE INDEX sessions_flow_id_idx ON sessions(flow_id);
CREATE INDEX webauthn_challenges_expiry_idx ON webauthn_challenges(expires_at);
CREATE INDEX webauthn_challenges_session_id_idx ON webauthn_challenges(session_id);
CREATE INDEX webauthn_challenges_flow_id_idx ON webauthn_challenges(flow_id);
CREATE INDEX webauthn_challenges_user_id_idx ON webauthn_challenges(user_id);
