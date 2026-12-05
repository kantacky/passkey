import { useQuery } from "@tanstack/react-query";
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useState } from "react";
import { Button } from "~/components/ui/button";
import { EmailVerificationFlow } from "../../components/EmailVerificationFlow";
import {
  ErrorMessage,
  Loading,
  Page,
  StatusMessage,
} from "../../components/Feedback";
import {
  EmailReauthentication,
  ReauthenticationPrompt,
  useReauthenticatedAction,
} from "../../components/Reauthentication";
import { client, unwrap } from "../../lib/api";
import { queryClient } from "../../lib/queryClient";
import {
  signalAllAcceptedCredentials,
  signalCurrentUserDetails,
} from "../../lib/signal";
import { meQueryOptions } from "../../queries/me";

export const Route = createFileRoute("/_authenticated/account")({
  component: AccountPage,
});

function AccountPage() {
  const me = useQuery(meQueryOptions);

  return (
    <Page
      title="アカウント"
      description="メールアドレスの変更とアカウント削除を行えます。"
    >
      {me.data ? (
        <EmailChangeSection
          userHandle={me.data.userHandle}
          currentEmail={me.data.email}
        />
      ) : null}
      {me.data ? (
        <DeleteAccountSection userHandle={me.data.userHandle} />
      ) : null}
      {me.isPending ? <Loading /> : null}
      {me.isError ? (
        <ErrorMessage>アカウント情報を読み込めませんでした。</ErrorMessage>
      ) : null}
    </Page>
  );
}

function EmailChangeSection({
  userHandle,
  currentEmail,
}: {
  userHandle: string;
  currentEmail: string;
}) {
  const [step, setStep] = useState<"idle" | "reauthenticating" | "ready">(
    "idle",
  );
  const [complete, setComplete] = useState("");

  return (
    <section aria-labelledby="email-change-heading">
      <h2 id="email-change-heading">メールアドレス変更</h2>
      <p>現在のメールアドレス: {currentEmail}</p>
      <p>
        現在のメールアドレスで本人確認をしてから、新しいメールアドレスの所有確認が完了すると変更されます。新旧両方のメールアドレスに通知が送信されます。
      </p>
      <StatusMessage>{complete}</StatusMessage>
      {step === "idle" && !complete ? (
        <Button type="button" onClick={() => setStep("reauthenticating")}>
          本人確認して変更を始める
        </Button>
      ) : null}
      {step === "reauthenticating" && !complete ? (
        <EmailReauthentication
          description={`変更を始める前に、現在のメールアドレス ${currentEmail} に確認コードを送信して本人確認を行います。`}
          onVerified={() => setStep("ready")}
        />
      ) : null}
      {step === "ready" && !complete ? (
        <EmailVerificationFlow
          purpose="email_change"
          title="新しいメールアドレスを入力"
          description="新しいメールアドレスに確認コードを送信します。"
          submitLabel="確認メールを送信"
          onVerified={async (_flowId, email) => {
            const signalled = await signalCurrentUserDetails(userHandle, email);
            await queryClient.invalidateQueries({ queryKey: ["me"] });
            setStep("idle");
            setComplete(
              signalled
                ? "メールアドレスを変更しました。パスワード管理に表示される情報も更新しました。"
                : "メールアドレスを変更しました。パスワード管理に表示されるメールアドレスは古いままの場合があります。サインインには影響しません。",
            );
          }}
        />
      ) : null}
    </section>
  );
}

function DeleteAccountSection({ userHandle }: { userHandle: string }) {
  const navigate = useNavigate();
  const action = useReauthenticatedAction<null, void>(
    async () => {
      await unwrap(client.DELETE("/me"));
    },
    async () => {
      await signalAllAcceptedCredentials(userHandle, []);
      queryClient.clear();
      void navigate({ to: "/sign-in" });
    },
  );

  return (
    <section aria-labelledby="delete-account-heading">
      <h2 id="delete-account-heading">アカウント削除</h2>
      <p>
        アカウント、パスキー、セッション、確認用のデータをすべて削除します。この操作は取り消せません。削除の前にメールアドレスで本人確認を行います。
      </p>
      <ErrorMessage>{action.error}</ErrorMessage>
      <Button
        type="button"
        variant="destructive"
        onClick={() => action.perform(null)}
        loading={action.busy}
        disabled={action.needsReauthentication}
      >
        アカウントを削除
      </Button>
      <ReauthenticationPrompt
        visible={action.needsReauthentication}
        onVerified={action.retryAfterReauthentication}
      />
    </section>
  );
}
