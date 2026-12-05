import { client, unwrap } from "./api";
import { signalUnknownCredential } from "./signal";
import { createPasskey, getPasskey, type JsonCredential } from "./webauthn";

export async function registerPasskey(): Promise<unknown> {
  const options = await unwrap(client.POST("/registrations/options"));
  const credential = await createPasskey(options);
  return unwrap(client.POST("/registrations", { body: credential }));
}

export async function authenticateWithPasskey(): Promise<unknown> {
  const options = await unwrap(
    client.POST("/authentications/options", { body: {} }),
  );
  const assertion = await getPasskey(options);
  try {
    return await unwrap(client.POST("/authentications", { body: assertion }));
  } catch (error) {
    if (
      error instanceof Error &&
      error.name === "ApiError" &&
      "code" in error &&
      error.code === "unknown_credential"
    ) {
      const credentialId =
        typeof assertion.id === "string"
          ? assertion.id
          : typeof assertion.rawId === "string"
            ? assertion.rawId
            : null;
      if (credentialId) void signalUnknownCredential(credentialId);
    }
    throw error;
  }
}

export async function reauthenticate(): Promise<void> {
  const options = await unwrap(
    client.POST("/authentications/options", { body: { reauth: true } }),
  );
  const assertion = await getPasskey(options);
  await unwrap(client.POST("/authentications", { body: assertion }));
}

export type { JsonCredential };
