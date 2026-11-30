import { useQuery } from "@tanstack/react-query";
import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import { Button } from "~/components/ui/button";
import {
  ErrorMessage,
  Loading,
  Page,
  StatusMessage,
} from "../../components/Feedback";
import {
  ReauthenticationPrompt,
  useReauthenticatedAction,
} from "../../components/Reauthentication";
import type { SessionInfo } from "../../lib/api";
import { queryClient } from "../../lib/queryClient";
import {
  revokeOtherSessions,
  revokeSession,
  sessionsQueryOptions,
} from "../../queries/sessions";

export const Route = createFileRoute("/_authenticated/sessions")({
  component: SessionsPage,
});

type RevokeRequest = { type: "one"; session: SessionInfo } | { type: "others" };

function SessionsPage() {
  const sessions = useQuery(sessionsQueryOptions);
  const [message, setMessage] = useState("");
  const action = useReauthenticatedAction<RevokeRequest, void>(
    async (request) => {
      if (request.type === "one") await revokeSession(request.session.id);
      else await revokeOtherSessions();
    },
    async () => {
      setMessage("セッションを失効しました。");
      await queryClient.invalidateQueries({ queryKey: ["sessions"] });
    },
  );

  return (
    <Page
      title="セッション"
      description="サインイン中の端末を確認し、不要なセッションを失効できます。"
    >
      {sessions.isPending ? <Loading /> : null}
      {sessions.isError ? (
        <ErrorMessage>セッション一覧を読み込めませんでした。</ErrorMessage>
      ) : null}
      <StatusMessage>{message}</StatusMessage>
      {sessions.data ? (
        <>
          <div className="mt-4 grid gap-4">
            {sessions.data.map((session) => (
              <article
                className="bg-card text-card-foreground flex gap-4 rounded-xl border p-4 shadow-sm"
                key={session.id}
              >
                <div className="flex-1 space-y-3">
                  <h2>
                    {session.deviceLabel}
                    {session.isCurrent ? "（このセッション）" : ""}
                  </h2>
                  <dl className="grid gap-1 text-sm">
                    <div className="flex gap-4">
                      <dt className="text-muted-foreground min-w-32">
                        作成日時
                      </dt>
                      <dd className="m-0">{formatDate(session.createdAt)}</dd>
                    </div>
                    <div className="flex gap-4">
                      <dt className="text-muted-foreground min-w-32">
                        最終アクセス
                      </dt>
                      <dd className="m-0">{formatDate(session.lastSeenAt)}</dd>
                    </div>
                  </dl>
                  {!session.isCurrent ? (
                    <Button
                      type="button"
                      variant="destructive"
                      onClick={() => action.perform({ type: "one", session })}
                      disabled={action.busy}
                    >
                      このセッションを失効
                    </Button>
                  ) : null}
                </div>
              </article>
            ))}
          </div>
          <section aria-labelledby="revoke-others-heading">
            <h2 id="revoke-others-heading">
              他のセッションをすべてサインアウト
            </h2>
            <p>この端末以外でサインイン中のセッションをすべて失効します。</p>
            <Button
              type="button"
              variant="destructive"
              onClick={() => action.perform({ type: "others" })}
              disabled={action.busy || sessions.data.length <= 1}
            >
              他のセッションをすべてサインアウト
            </Button>
          </section>
        </>
      ) : null}
      <ReauthenticationPrompt
        visible={action.needsReauthentication}
        busy={action.busy}
        error={action.error}
        onReauthenticate={() => void action.reauthenticateAndRetry()}
      />
      {!action.needsReauthentication ? (
        <ErrorMessage>{action.error}</ErrorMessage>
      ) : null}
    </Page>
  );
}

function formatDate(value: string): string {
  return new Intl.DateTimeFormat("ja-JP", {
    dateStyle: "medium",
    timeStyle: "short",
  }).format(new Date(value));
}
