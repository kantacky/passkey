import { queryOptions } from "@tanstack/react-query";
import { client, unwrap } from "../lib/api";

export const meQueryOptions = queryOptions({
  queryKey: ["me"],
  queryFn: ({ signal }) => unwrap(client.GET("/me", { signal })),
  staleTime: 5_000,
});

export async function signOut(): Promise<void> {
  await unwrap(client.DELETE("/sessions/current"));
}
