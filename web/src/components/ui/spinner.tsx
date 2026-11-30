import { Loader2Icon } from "lucide-react";
import type * as React from "react";
import { cn } from "~/lib/utils";

function Spinner({
  className,
  decorative = false,
  ...props
}: React.ComponentProps<"svg"> & { decorative?: boolean }) {
  return (
    <Loader2Icon
      {...(decorative
        ? { "aria-hidden": true }
        : { role: "status", "aria-label": "読み込み中" })}
      className={cn("size-4 animate-spin", className)}
      {...props}
    />
  );
}

export { Spinner };
