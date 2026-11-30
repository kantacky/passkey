import {
  createFileRoute,
  Link,
  Outlet,
  redirect,
  useNavigate,
} from "@tanstack/react-router";
import { useState } from "react";
import { Button } from "~/components/ui/button";
import { ErrorMessage } from "../components/Feedback";
import type { Me } from "../lib/api";
import { queryClient } from "../lib/queryClient";
import { meQueryOptions, signOut } from "../queries/me";

export const Route = createFileRoute("/_authenticated")({
  beforeLoad: async () => {
    let me: Me;
    try {
      me = await queryClient.ensureQueryData(meQueryOptions);
    } catch {
      throw redirect({ to: "/sign-in" });
    }
    if (me.kind === "recovery") throw redirect({ to: "/create-passkey" });
    return { me };
  },
  component: AuthenticatedLayout,
});

function AuthenticatedLayout() {
  const navigate = useNavigate();
  const [error, setError] = useState("");
  const logout = async () => {
    try {
      await signOut();
      queryClient.clear();
      void navigate({ to: "/sign-in" });
    } catch {
      setError("サインアウトできませんでした。もう一度お試しください。");
    }
  };

  return (
    <div>
      <header className="bg-card flex items-center gap-6 border-b px-4 py-3">
        <Link
          to="/passkeys"
          className="text-lg font-bold no-underline hover:no-underline"
        >
          Passkey
        </Link>
        <nav
          aria-label="アカウント設定"
          className="flex flex-1 gap-4 text-sm [&_a]:text-muted-foreground [&_a[aria-current=page]]:text-foreground [&_a[aria-current=page]]:font-semibold"
        >
          <Link to="/passkeys" activeProps={{ "aria-current": "page" }}>
            パスキー
          </Link>
          <Link to="/sessions" activeProps={{ "aria-current": "page" }}>
            セッション
          </Link>
          <Link to="/account" activeProps={{ "aria-current": "page" }}>
            アカウント
          </Link>
        </nav>
        <Button
          type="button"
          variant="outline"
          size="sm"
          onClick={() => void logout()}
        >
          サインアウト
        </Button>
      </header>
      <ErrorMessage>{error}</ErrorMessage>
      <Outlet />
    </div>
  );
}
