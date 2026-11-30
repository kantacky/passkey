import { CircleAlertIcon, CircleCheckIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Alert, AlertDescription } from "~/components/ui/alert";
import { Spinner } from "~/components/ui/spinner";

export function ErrorMessage({
  children,
  id,
}: {
  children: ReactNode;
  id?: string;
}) {
  if (!children) return null;
  return (
    <Alert variant="destructive" role="alert" id={id} className="my-4">
      <CircleAlertIcon />
      <AlertDescription>{children}</AlertDescription>
    </Alert>
  );
}

export function StatusMessage({ children }: { children: ReactNode }) {
  if (!children) return null;
  return (
    <Alert variant="success" aria-live="polite" className="my-4">
      <CircleCheckIcon />
      <AlertDescription>{children}</AlertDescription>
    </Alert>
  );
}

export function Loading({ label = "読み込んでいます…" }: { label?: string }) {
  return (
    <div
      className="text-muted-foreground flex items-center justify-center gap-2 py-8 text-sm"
      aria-live="polite"
    >
      <Spinner className="size-6" aria-label={label} />
      <span>{label}</span>
    </div>
  );
}

export function Page({
  title,
  description,
  children,
}: {
  title: string;
  description?: string;
  children: ReactNode;
}) {
  return (
    <main className="mx-auto max-w-3xl px-4 pt-8 pb-16">
      <section
        className="space-y-6 [&_section]:space-y-3 [&_form]:space-y-3"
        aria-labelledby="page-title"
      >
        <div className="space-y-2">
          <h1 id="page-title">{title}</h1>
          {description ? (
            <p className="text-muted-foreground">{description}</p>
          ) : null}
        </div>
        {children}
      </section>
    </main>
  );
}
