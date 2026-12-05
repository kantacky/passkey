import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useEffect, useRef, useState } from "react";
import { Button } from "~/components/ui/button";
import { ErrorMessage, Page } from "../components/Feedback";
import { isApiError } from "../lib/api";
import { authenticateWithPasskey } from "../lib/passkey-actions";
import { queryClient } from "../lib/queryClient";
import { classifyWebAuthnError, webAuthnErrorMessage } from "../lib/webauthn";

export const Route = createFileRoute("/sign-in")({
  component: SignInPage,
});

function SignInPage() {
  const navigate = useNavigate();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const autoStarted = useRef(false);

  const signIn = async ({ automatic = false } = {}) => {
    setBusy(true);
    setError("");
    try {
      await authenticateWithPasskey();
      await queryClient.invalidateQueries({ queryKey: ["me"] });
      void navigate({ to: "/passkeys" });
    } catch (cause) {
      // 自動で出したダイアログを閉じただけならエラーにしない
      if (automatic && classifyWebAuthnError(cause) === "cancelled") return;
      handleError(cause, setError);
    } finally {
      setBusy(false);
    }
  };

  // 画面を開いたらすぐにパスキーのダイアログを出す
  useEffect(() => {
    if (autoStarted.current) return;
    autoStarted.current = true;
    void signIn({ automatic: true });
  });

  return (
    <Page title="サインイン" description="パスキーでサインインしてください。">
      <ErrorMessage>{error}</ErrorMessage>
      <Button type="button" onClick={() => void signIn()} loading={busy}>
        パスキーでサインイン
      </Button>
      <nav
        className="mt-6 flex flex-wrap gap-4 text-sm"
        aria-label="その他の操作"
      >
        <Link to="/sign-up">アカウントを作成</Link>
        <Link to="/recover">アカウントを回復</Link>
      </nav>
    </Page>
  );
}

function handleError(cause: unknown, setError: (message: string) => void) {
  if (isApiError(cause, "unknown_credential")) {
    setError(
      "このパスキーは使えません。削除されたパスキーです。別のパスキーを選ぶか、アカウントを回復してください。",
    );
  } else if (isApiError(cause, "invalid_challenge")) {
    setError("時間切れです。もう一度お試しください。");
  } else if (isApiError(cause, "rate_limited")) {
    setError(
      cause.retryAfter
        ? `試行回数が多すぎます。${cause.retryAfter} 秒後に再試行できます。`
        : "試行回数が多すぎます。時間をおいて再試行してください。",
    );
  } else if (isApiError(cause)) {
    setError(cause.message);
  } else {
    const classified = webAuthnErrorMessage(
      classifyWebAuthnError(cause),
      "get",
    );
    setError(`${classified.title}。${classified.description}`);
  }
}
