import { QueryClientProvider } from "@tanstack/react-query";
import {
  createMemoryHistory,
  createRouter,
  RouterProvider,
} from "@tanstack/react-router";
import { useState } from "react";
import { queryClient } from "~/lib/queryClient";
import { routeTree } from "~/routeTree.gen";

/** 指定したパスからアプリ全体を描画する */
export function AppAt({ path }: { path: string }) {
  const [router] = useState(() => {
    queryClient.clear();
    return createRouter({
      routeTree,
      history: createMemoryHistory({ initialEntries: [path] }),
    });
  });
  return (
    <QueryClientProvider client={queryClient}>
      <RouterProvider router={router} />
    </QueryClientProvider>
  );
}
