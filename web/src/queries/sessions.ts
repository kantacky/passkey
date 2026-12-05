import { queryOptions } from "@tanstack/react-query";
import { client, type SessionInfo, unwrap } from "../lib/api";

export const sessionsQueryOptions = queryOptions({
  queryKey: ["sessions"],
  queryFn: ({ signal }) => fetchSessions(signal),
});

export async function fetchSessions(
  signal?: AbortSignal,
): Promise<SessionInfo[]> {
  const response = await unwrap(client.GET("/sessions", { signal }));
  return response.sessions;
}

export async function revokeSession(id: string): Promise<void> {
  await unwrap(client.DELETE("/sessions/{id}", { params: { path: { id } } }));
}

export async function revokeOtherSessions(): Promise<void> {
  await unwrap(client.POST("/sessions/revoke-others"));
}
