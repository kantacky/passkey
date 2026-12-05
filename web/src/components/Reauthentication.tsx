import { useMutation, useQuery } from "@tanstack/react-query";
import { useRef, useState } from "react";
import { isApiError } from "../lib/api";
import { meQueryOptions } from "../queries/me";
import { EmailVerificationFlow } from "./EmailVerificationFlow";

/**
 * 本人確認（メール確認）が必要な操作を実行する。サーバーが `reauthentication_required` を返したら
 * 本人確認を求め、確認後に同じ引数で再実行する。
 */
export function useReauthenticatedAction<TArgs, TResult>(
  action: (args: TArgs) => Promise<TResult>,
  onSuccess?: (result: TResult) => void | Promise<void>,
) {
  const [needsReauthentication, setNeedsReauthentication] = useState(false);
  const [error, setError] = useState("");
  const pendingRef = useRef<{ args: TArgs } | null>(null);

  const mutation = useMutation({
    mutationFn: (args: TArgs) => action(args),
    onSuccess: (result) => {
      pendingRef.current = null;
      setNeedsReauthentication(false);
      setError("");
      void onSuccess?.(result);
    },
    onError: (cause, args) => {
      if (isApiError(cause, "reauthentication_required")) {
        pendingRef.current = { args };
        setNeedsReauthentication(true);
        setError("");
        return;
      }
      setError(isApiError(cause) ? cause.message : describeError(cause));
    },
  });

  const perform = (args: TArgs) => {
    setError("");
    mutation.mutate(args);
  };

  const retryAfterReauthentication = () => {
    const pending = pendingRef.current;
    if (!pending) return;
    setNeedsReauthentication(false);
    setError("");
    mutation.mutate(pending.args);
  };

  return {
    perform,
    needsReauthentication,
    retryAfterReauthentication,
    error,
    busy: mutation.isPending,
    setError,
  };
}

function describeError(cause: unknown): string {
  return cause instanceof Error && cause.message
    ? cause.message
    : "操作を完了できませんでした。もう一度お試しください。";
}

/** 現在のメールアドレスに確認コードを送り、本人確認する。 */
export function EmailReauthentication({
  onVerified,
  title = "本人確認",
  description,
}: {
  onVerified: () => void;
  title?: string;
  description?: string;
}) {
  const me = useQuery(meQueryOptions);
  if (!me.data) return null;
  return (
    <EmailVerificationFlow
      purpose="reauthentication"
      fixedEmail={me.data.email}
      title={title}
      description={
        description ??
        `この操作はアカウントの安全に関わるため、${me.data.email} に確認コードを送信して本人確認を行います。`
      }
      submitLabel="確認コードを送信"
      onVerified={() => onVerified()}
    />
  );
}

export function ReauthenticationPrompt({
  visible,
  onVerified,
}: {
  visible: boolean;
  onVerified: () => void;
}) {
  if (!visible) return null;
  return (
    <section
      className="mt-6 space-y-3 border-t pt-4"
      aria-labelledby="reauthentication-heading"
    >
      <h2 id="reauthentication-heading">続行するには本人確認が必要です</h2>
      <EmailReauthentication title="" onVerified={onVerified} />
    </section>
  );
}
