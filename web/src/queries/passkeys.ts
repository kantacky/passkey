import { queryOptions } from "@tanstack/react-query";
import { client, type Passkey, unwrap } from "../lib/api";

export const passkeysQueryOptions = queryOptions({
  queryKey: ["passkeys"],
  queryFn: ({ signal }) => fetchPasskeys(signal),
});

export async function fetchPasskeys(signal?: AbortSignal): Promise<Passkey[]> {
  const response = await unwrap(client.GET("/passkeys", { signal }));
  return response.passkeys;
}

export function renamePasskey(
  id: string,
  name: string | null,
): Promise<Passkey> {
  return unwrap(
    client.PATCH("/passkeys/{id}", {
      params: { path: { id } },
      body: { name },
    }),
  );
}

export async function deletePasskey(id: string): Promise<string[]> {
  const response = await unwrap(
    client.DELETE("/passkeys/{id}", { params: { path: { id } } }),
  );
  return response.allAcceptedCredentialIds;
}
