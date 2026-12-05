import createClient from "openapi-fetch";
import type { components, paths } from "./api.gen";

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly retryAfter: number | null;

  constructor(
    status: number,
    code: string,
    message: string,
    retryAfter: number | null = null,
  ) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.retryAfter = retryAfter;
  }
}

/**
 * openapi/openapi.yaml から生成した型付きクライアント。
 * fetch は呼び出し時に解決し、テストや Storybook で差し替えた globalThis.fetch を使えるようにする。
 */
export const client = createClient<paths>({
  baseUrl: "/api/v1",
  credentials: "same-origin",
  fetch: (request) => globalThis.fetch(request),
});

type FetchResult<T> = {
  data?: T;
  error?: unknown;
  response: Response;
};

/** 成功時は本文を返し、失敗時は ApiError を投げる */
export async function unwrap<T>(promise: Promise<FetchResult<T>>): Promise<T> {
  const { data, error, response } = await promise;
  if (!response.ok) {
    const retryAfterHeader = response.headers.get("Retry-After");
    const retryAfter =
      retryAfterHeader === null ? null : Number(retryAfterHeader);
    const detail =
      error && typeof error === "object"
        ? (error as { error?: { code?: unknown; message?: unknown } }).error
        : undefined;
    throw new ApiError(
      response.status,
      typeof detail?.code === "string" ? detail.code : "request_failed",
      typeof detail?.message === "string"
        ? detail.message
        : "通信に失敗しました。時間をおいてもう一度お試しください。",
      Number.isFinite(retryAfter) ? retryAfter : null,
    );
  }
  return data as T;
}

export function isApiError(error: unknown, code?: string): error is ApiError {
  return (
    error instanceof ApiError && (code === undefined || error.code === code)
  );
}

type Schemas = components["schemas"];

export type Me = Schemas["MeResponse"];
export type Passkey = Schemas["Passkey"];
export type SessionInfo = Schemas["SessionInfo"];
export type VerificationPurpose = Schemas["VerificationPurpose"];

export function algorithmName(alg: number | null | undefined): string | null {
  switch (alg) {
    case null:
    case undefined:
      return null;
    case -7:
      return "ES256";
    case -8:
      return "EdDSA";
    case -257:
      return "RS256";
    default:
      return `COSE ${alg}`;
  }
}
