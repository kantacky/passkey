import type { Me, Passkey, SessionInfo } from "~/lib/api";
import type { MockHandlers } from "./mock-api";

const hoursAgo = (hours: number) =>
  new Date(Date.now() - hours * 60 * 60 * 1000).toISOString();

export const me: Me = {
  id: "user-1",
  email: "user@example.com",
  userHandle: "dXNlci0x",
  kind: "normal",
};

export const recoveryMe: Me = { ...me, kind: "recovery" };

export const syncedPasskey: Passkey = {
  id: "passkey-1",
  name: "iCloud キーチェーン",
  providerName: "iCloud キーチェーン",
  createdAt: "2026-04-01T09:00:00Z",
  lastUsedAt: hoursAgo(2),
  backupEligible: true,
  backupState: true,
  alg: -7,
  transports: ["internal", "hybrid"],
};

export const syncablePasskey: Passkey = {
  id: "passkey-2",
  name: "仕事用 Mac",
  customName: "仕事用 Mac",
  providerName: "Google パスワード マネージャー",
  createdAt: "2026-06-12T12:30:00Z",
  backupEligible: true,
  backupState: false,
  alg: -7,
  transports: ["internal", "hybrid"],
};

export const securityKeyPasskey: Passkey = {
  id: "passkey-3",
  name: "セキュリティキー",
  createdAt: "2026-08-20T03:15:00Z",
  lastUsedAt: hoursAgo(240),
  backupEligible: false,
  backupState: false,
  alg: -7,
  transports: ["internal", "hybrid"],
};

export const currentSession: SessionInfo = {
  id: "session-1",
  deviceLabel: "Chrome（macOS）",
  createdAt: hoursAgo(48),
  lastSeenAt: hoursAgo(0),
  isCurrent: true,
};

export const otherSessions: SessionInfo[] = [
  {
    id: "session-2",
    deviceLabel: "Safari（iPhone）",
    createdAt: hoursAgo(240),
    lastSeenAt: hoursAgo(5),
    isCurrent: false,
  },
  {
    id: "session-3",
    deviceLabel: "Firefox（Windows）",
    createdAt: hoursAgo(720),
    lastSeenAt: hoursAgo(300),
    isCurrent: false,
  },
];

/** サインイン済みの画面で共通して使うモック */
export const signedIn: MockHandlers = {
  "GET /me": { body: me },
  "DELETE /sessions/current": { status: 204 },
};

export const emailVerificationStarted: MockHandlers = {
  "POST /email-verifications": {
    status: 202,
    body: {
      id: "flow-1",
      status: "pending",
    },
  },
  "GET /email-verifications/flow-1": {
    body: { id: "flow-1", status: "pending" },
  },
};
