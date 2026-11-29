export interface EmailSender {
  send(message: {
    from: string;
    to: string;
    subject: string;
    text: string;
  }): Promise<{ messageId?: string }>;
}

type D1Param = null | number | string | { blob: string };
type D1BatchRequest = {
  statements: Array<{ sql: string; params?: D1Param[] }>;
};

export async function handleD1Request(
  request: Request,
  db: D1Database,
): Promise<Response> {
  if (request.method !== "POST" || new URL(request.url).pathname !== "/batch")
    return Response.json({ error: "not found" }, { status: 404 });
  let body: D1BatchRequest;
  try {
    body = (await request.json()) as D1BatchRequest;
  } catch {
    return Response.json({ error: "invalid json" }, { status: 400 });
  }
  if (!Array.isArray(body.statements) || body.statements.length === 0)
    return Response.json({ error: "no statements" }, { status: 400 });

  try {
    const prepared = body.statements.map((statement) =>
      db.prepare(statement.sql).bind(...(statement.params ?? []).map(toD1)),
    );
    // batch() runs the statements sequentially in one implicit transaction.
    const results = await db.batch<Record<string, unknown>>(prepared);
    return Response.json({
      results: results.map((result) => ({
        rows: (result.results ?? []).map(fromD1Row),
        changes: result.meta?.changes ?? 0,
      })),
    });
  } catch (error) {
    // Constraint failures are expected (guards, unique keys); the server maps them by message.
    const message = errorMessage(error);
    return Response.json({ error: message }, { status: 409 });
  }
}

export async function handleMailRequest(
  request: Request,
  env: { EMAIL: EmailSender; MAIL_FROM: string },
): Promise<Response> {
  if (request.method !== "POST" || new URL(request.url).pathname !== "/send")
    return Response.json({ error: "not found" }, { status: 404 });
  const body = (await request.json().catch(() => null)) as {
    to?: unknown;
    subject?: unknown;
    text?: unknown;
  } | null;
  if (
    typeof body?.to !== "string" ||
    typeof body.subject !== "string" ||
    typeof body.text !== "string"
  )
    return Response.json({ error: "invalid message" }, { status: 400 });
  try {
    await env.EMAIL.send({
      from: env.MAIL_FROM,
      to: body.to,
      subject: body.subject,
      text: body.text,
    });
    return new Response(null, { status: 204 });
  } catch (error) {
    console.warn("mail send failed", errorMessage(error));
    return Response.json({ error: "send failed" }, { status: 502 });
  }
}

function toD1(value: D1Param): unknown {
  if (value !== null && typeof value === "object")
    return base64ToBytes(value.blob);
  return value;
}

function fromD1Row(row: Record<string, unknown>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(row)) {
    if (value instanceof ArrayBuffer)
      out[key] = { blob: bytesToBase64(new Uint8Array(value)) };
    else if (ArrayBuffer.isView(value))
      out[key] = {
        blob: bytesToBase64(
          new Uint8Array(value.buffer, value.byteOffset, value.byteLength),
        ),
      };
    else if (Array.isArray(value))
      // D1 returns BLOB columns as arrays of byte values.
      out[key] = { blob: bytesToBase64(Uint8Array.from(value as number[])) };
    else out[key] = value ?? null;
  }
  return out;
}

function base64ToBytes(value: string): Uint8Array {
  const binary = atob(value);
  const bytes = new Uint8Array(binary.length);
  for (let index = 0; index < binary.length; index += 1)
    bytes[index] = binary.charCodeAt(index);
  return bytes;
}

function bytesToBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let index = 0; index < bytes.length; index += 0x8000)
    binary += String.fromCharCode(...bytes.subarray(index, index + 0x8000));
  return btoa(binary);
}

function errorMessage(error: unknown): string {
  if (error instanceof Error) {
    const cause = (error as Error & { cause?: unknown }).cause;
    return cause instanceof Error
      ? `${error.message}: ${cause.message}`
      : error.message;
  }
  return String(error);
}
