-- Allow email verifications with purpose 'reauthentication' (email-based step-up that replaces
-- passkey reauthentication). SQLite cannot alter a CHECK constraint, so the table is rebuilt.
-- Flows live for at most 25 minutes; dropping the old table may clear flow references held by
-- in-flight challenges and recovery sessions, which only makes those users restart the flow.

PRAGMA defer_foreign_keys = true;

CREATE TABLE email_verifications_new (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL COLLATE NOCASE,
    purpose TEXT NOT NULL CHECK (purpose IN ('signup', 'recovery', 'email_change', 'reauthentication')),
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

INSERT INTO email_verifications_new SELECT * FROM email_verifications;
DROP TABLE email_verifications;
ALTER TABLE email_verifications_new RENAME TO email_verifications;

CREATE INDEX email_verifications_email_idx ON email_verifications(email);
CREATE INDEX email_verifications_secret_hash_idx ON email_verifications(secret_hash);
CREATE INDEX email_verifications_session_id_idx ON email_verifications(session_id);
