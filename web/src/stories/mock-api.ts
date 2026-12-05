export type MockResponse = {
  status?: number;
  body?: unknown;
  headers?: Record<string, string>;
};

/** 応答を返さず、読み込み中のままにする */
export const pending = Symbol("pending");

export type MockHandler =
  | MockResponse
  | typeof pending
  | ((request: { body: unknown }) => MockResponse | typeof pending);

/** キーは "GET /me" のように、メソッドと /api/v1 以降のパスで指定する */
export type MockHandlers = Record<string, MockHandler>;

export function apiError(
  status: number,
  code: string,
  message = "エラーが発生しました。",
  headers?: Record<string, string>,
): MockResponse {
  return { status, body: { error: { code, message } }, headers };
}

export function installMockApi(handlers: MockHandlers): () => void {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const request = new Request(
      typeof input === "string" || input instanceof URL
        ? new URL(input, window.location.origin)
        : input,
      init,
    );
    const url = new URL(request.url);
    if (!url.pathname.startsWith("/api/v1")) return originalFetch(input, init);
    const method = request.method.toUpperCase();
    const key = `${method} ${url.pathname.slice("/api/v1".length)}`;
    const handler = handlers[key];
    if (handler === undefined) {
      console.warn(`[mock-api] 未定義のリクエスト: ${key}`);
      return json(apiError(404, "not_found", `モック未定義: ${key}`));
    }
    const text = await request.text();
    const body = text ? JSON.parse(text) : undefined;
    const response =
      typeof handler === "function" ? handler({ body }) : handler;
    if (response === pending) return new Promise<Response>(() => undefined);
    return json(response);
  }) as typeof fetch;
  return () => {
    globalThis.fetch = originalFetch;
  };
}

function json({ status = 200, body, headers }: MockResponse): Response {
  return new Response(body === undefined ? null : JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...headers },
  });
}
