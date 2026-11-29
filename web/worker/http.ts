/** Headers a client must not be able to set on the request the API server sees. */
const STRIPPED_HEADERS = [
  "Host",
  "X-Forwarded-For",
  "X-Real-IP",
  "X-Client-IP",
  "CF-Connecting-IP",
  "CF-IPCountry",
  "X-Client-Country",
];

/** Builds the request forwarded to the container, with client metadata set only by the Worker. */
export function containerRequest(
  request: Request,
  clientIp: string,
  country: string | null,
): Request {
  const headers = new Headers(request.headers);
  for (const name of STRIPPED_HEADERS) headers.delete(name);
  headers.set("X-Client-IP", clientIp);
  if (country) headers.set("X-Client-Country", country);

  const url = new URL(request.url);
  return new Request(new URL(url.pathname + url.search, "http://container/"), {
    method: request.method,
    headers,
    body:
      request.method === "GET" || request.method === "HEAD"
        ? undefined
        : request.body,
    redirect: "manual",
  });
}

export function cloudflareCountry(request: Request): string | null {
  const cf = (request as Request & { cf?: { country?: unknown } }).cf;
  return typeof cf?.country === "string" && cf.country.length > 0
    ? cf.country
    : null;
}

export function rateLimitKey(clientIp: string): string {
  if (!clientIp.includes(":")) return clientIp;
  if (clientIp.includes(".")) return clientIp;
  const [leftPart, rightPart, extra] = clientIp.split("::");
  if (extra !== undefined) return clientIp;
  const left = leftPart ? leftPart.split(":") : [];
  const right = rightPart ? rightPart.split(":") : [];
  const missing = 8 - left.length - right.length;
  if (missing < 0) return clientIp;
  const groups =
    rightPart === undefined
      ? left
      : [...left, ...Array<string>(missing).fill("0"), ...right];
  if (groups.length !== 8) return clientIp;
  return `${groups.slice(0, 4).join(":")}::`;
}
