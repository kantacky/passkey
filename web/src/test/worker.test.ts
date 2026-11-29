import { Database } from "bun:sqlite";
import { describe, expect, test } from "bun:test";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import {
  type EmailSender,
  handleD1Request,
  handleMailRequest,
} from "../../worker/bindings";
import {
  cloudflareCountry,
  containerRequest,
  rateLimitKey,
} from "../../worker/http";

describe("worker helpers", () => {
  test("IPv6 レート制限キーは /64 に丸める", () => {
    expect(rateLimitKey("192.0.2.10")).toBe("192.0.2.10");
    expect(rateLimitKey("2001:db8:abcd:1234:1111:2222:3333:4444")).toBe(
      "2001:db8:abcd:1234::",
    );
  });

  test("Cloudflare の国コードだけを転送用に読む", () => {
    const request = new Request("https://passkey.kantacky.com/api/v1/me");
    Object.defineProperty(request, "cf", { value: { country: "JP" } });

    expect(cloudflareCountry(request)).toBe("JP");
    expect(
      cloudflareCountry(new Request("https://passkey.kantacky.com")),
    ).toBeNull();
  });

  test("コンテナへのリクエストはクライアント由来のメタデータを差し替える", () => {
    const forwarded = containerRequest(
      new Request("https://passkey.kantacky.com/api/v1/example?x=1", {
        headers: {
          "X-Forwarded-For": "203.0.113.1",
          "X-Real-IP": "203.0.113.1",
          "X-Client-IP": "203.0.113.1",
          "X-Client-Country": "ZZ",
          "CF-IPCountry": "ZZ",
          "CF-Connecting-IP": "198.51.100.24",
          Authorization: "Bearer user-token",
        },
      }),
      "198.51.100.24",
      "JP",
    );
    const url = new URL(forwarded.url);
    expect(url.pathname + url.search).toBe("/api/v1/example?x=1");
    expect(forwarded.headers.get("x-client-ip")).toBe("198.51.100.24");
    expect(forwarded.headers.get("x-client-country")).toBe("JP");
    for (const name of [
      "x-forwarded-for",
      "x-real-ip",
      "cf-ipcountry",
      "cf-connecting-ip",
    ])
      expect(forwarded.headers.get(name)).toBeNull();
    // happy-dom replaces Request in tests and drops browser-forbidden headers such as Cookie.
    expect(forwarded.headers.get("authorization")).toBe("Bearer user-token");
  });
});

describe("D1 outbound handler", () => {
  test("バッチは原子的に実行され、BLOB は base64 で往復する", async () => {
    const db = fakeD1();
    const blob = btoa(String.fromCharCode(...new Uint8Array(64).fill(7)));
    const ok = await d1(db, [
      {
        sql: "INSERT INTO users (id, user_handle, email, created_at) VALUES (?, ?, ?, ?)",
        params: ["u1", { blob }, "a@example.com", 1],
      },
      {
        sql: "SELECT user_handle, email FROM users WHERE email = ?",
        params: ["A@example.com"],
      },
    ]);
    expect(ok.status).toBe(200);
    const body = (await ok.json()) as {
      results: Array<{ rows: Array<Record<string, unknown>>; changes: number }>;
    };
    expect(body.results[0].changes).toBe(1);
    expect(body.results[1].rows).toEqual([
      { user_handle: { blob }, email: "a@example.com" },
    ]);

    const guarded = await d1(db, [
      {
        sql: "UPDATE users SET email = ? WHERE id = ?",
        params: ["b@example.com", "u1"],
      },
      {
        sql: "INSERT INTO tx_guard (reason) SELECT ? WHERE NOT (0)",
        params: ["flow_unavailable"],
      },
    ]);
    expect(guarded.status).toBe(409);
    expect(((await guarded.json()) as { error: string }).error).toContain(
      "CHECK constraint failed: flow_unavailable",
    );
    const after = await d1(db, [
      { sql: "SELECT email FROM users", params: [] },
    ]);
    expect(
      ((await after.json()) as { results: Array<{ rows: unknown[] }> })
        .results[0].rows,
    ).toEqual([{ email: "a@example.com" }]);
  });
});

describe("mail outbound handler", () => {
  test("送信元は Worker 側で固定する", async () => {
    const sent: unknown[] = [];
    const EMAIL: EmailSender = {
      async send(message) {
        sent.push(message);
        return { messageId: "m1" };
      },
    };
    const response = await handleMailRequest(
      new Request("http://mail.internal/send", {
        method: "POST",
        body: JSON.stringify({
          to: "u@example.com",
          subject: "s",
          text: "t",
          from: "evil@example.com",
        }),
      }),
      { EMAIL, MAIL_FROM: "no-reply@mail.passkey.kantacky.com" },
    );
    expect(response.status).toBe(204);
    expect(sent).toEqual([
      {
        from: "no-reply@mail.passkey.kantacky.com",
        to: "u@example.com",
        subject: "s",
        text: "t",
      },
    ]);
  });
});

function d1(
  db: D1Database,
  statements: Array<{ sql: string; params: unknown[] }>,
) {
  return handleD1Request(
    new Request("http://d1.internal/batch", {
      method: "POST",
      body: JSON.stringify({ statements }),
    }),
    db,
  );
}

/** Minimal D1 emulation on bun:sqlite with the production migrations applied. */
function fakeD1(): D1Database {
  const sqlite = new Database(":memory:");
  sqlite.exec("PRAGMA foreign_keys = ON");
  const dir = join(import.meta.dir, "../../../server/migrations");
  for (const file of readdirSync(dir)
    .filter((name) => name.endsWith(".sql"))
    .sort())
    sqlite.exec(readFileSync(join(dir, file), "utf8"));

  const prepare = (sql: string) => {
    let values: unknown[] = [];
    const statement = {
      bind(...params: unknown[]) {
        values = params;
        return statement;
      },
      run() {
        const query = sqlite.prepare(sql);
        const rows = query.all(...(values as never[])) as Array<
          Record<string, unknown>
        >;
        const changes = /^\s*select/i.test(sql)
          ? 0
          : (sqlite.query("SELECT changes() AS n").get() as { n: number }).n;
        return { results: rows, meta: { changes } };
      },
    };
    return statement;
  };
  return {
    prepare,
    async batch(statements: Array<ReturnType<typeof prepare>>) {
      return sqlite.transaction(() => statements.map((s) => s.run()))();
    },
  } as unknown as D1Database;
}
