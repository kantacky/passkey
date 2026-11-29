import { getContainer } from "@cloudflare/containers";
import { type ContainerEnv, PasskeyServer } from "./container";
import { cloudflareCountry, containerRequest, rateLimitKey } from "./http";

export { ContainerProxy } from "@cloudflare/containers";
export { PasskeyServer };

export interface Env extends ContainerEnv {
  PASSKEY_SERVER: DurableObjectNamespace<PasskeyServer>;
  APPLE_TEAM_ID: string;
  API_RATE_LIMIT?: RateLimit;
  ASSETS?: Fetcher;
}

/** All state lives in D1, so a single named instance serves every request. */
const CONTAINER_INSTANCE = "api";

const SECURITY_HEADERS: Record<string, string> = {
  "Strict-Transport-Security": "max-age=63072000; includeSubDomains",
  "Content-Security-Policy":
    "default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; object-src 'none'",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
};

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    if (url.pathname === "/.well-known/apple-app-site-association") {
      return withSecurityHeaders(appleAppSiteAssociation(env));
    }

    if (url.pathname.startsWith("/api/")) {
      if (!url.pathname.startsWith("/api/v1/")) {
        return withSecurityHeaders(errorJson(404, "not_found", "Not found"));
      }
      try {
        return withSecurityHeaders(await proxyApi(request, env));
      } catch (error) {
        console.warn(
          "api proxy failed",
          error instanceof Error ? error.message : String(error),
        );
        return withSecurityHeaders(
          errorJson(
            502,
            "upstream_unavailable",
            "Upstream service unavailable",
          ),
        );
      }
    }

    if (url.pathname.startsWith("/.well-known/")) {
      return withSecurityHeaders(errorJson(404, "not_found", "Not found"));
    }

    if (env.ASSETS) return env.ASSETS.fetch(request);
    return withSecurityHeaders(errorJson(404, "not_found", "Not found"));
  },

  async scheduled(_controller: ScheduledController, env: Env): Promise<void> {
    const response = await getContainer(
      env.PASSKEY_SERVER,
      CONTAINER_INSTANCE,
    ).fetch("http://container/internal/cleanup", { method: "POST" });
    if (!response.ok) throw new Error(`cleanup failed: ${response.status}`);
  },
} satisfies ExportedHandler<Env>;

function appleAppSiteAssociation(env: Env): Response {
  const body = {
    webcredentials: {
      apps: [`${env.APPLE_TEAM_ID}.com.kantacky.Passkey`],
    },
    applinks: {
      details: [
        {
          appIDs: [`${env.APPLE_TEAM_ID}.com.kantacky.Passkey`],
          components: [{ "/": "/app/verify" }],
        },
      ],
    },
  };
  return new Response(JSON.stringify(body), {
    status: 200,
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": "public, max-age=300",
    },
  });
}

async function proxyApi(request: Request, env: Env): Promise<Response> {
  const clientIp = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const limited = await isRateLimited(env, clientIp);
  if (limited) {
    return errorJson(429, "rate_limited", "Too many requests", {
      "Retry-After": "60",
    });
  }

  return getContainer(env.PASSKEY_SERVER, CONTAINER_INSTANCE).fetch(
    containerRequest(request, clientIp, cloudflareCountry(request)),
  );
}

async function isRateLimited(env: Env, clientIp: string): Promise<boolean> {
  if (!env.API_RATE_LIMIT) return false;
  try {
    const outcome = await env.API_RATE_LIMIT.limit({
      key: rateLimitKey(clientIp),
    });
    return !outcome.success;
  } catch (error) {
    console.warn(
      "rate limiting unavailable",
      error instanceof Error ? error.message : String(error),
    );
    return false;
  }
}

function errorJson(
  status: number,
  code: string,
  message: string,
  headers: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify({ error: { code, message } }), {
    status,
    headers: {
      "Content-Type": "application/json",
      ...headers,
    },
  });
}

function withSecurityHeaders(response: Response): Response {
  const secured = new Response(response.body, response);
  for (const [name, value] of Object.entries(SECURITY_HEADERS))
    secured.headers.set(name, value);
  return secured;
}
