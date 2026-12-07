"use client";

import type { ReactNode } from "react";

import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { isUnauthenticated } from "@/lib/api/errors";
import { useMe } from "@/lib/api/hooks";

function ShellSkeleton() {
  return (
    <div aria-busy="true" aria-label="Loading" className="flex flex-col gap-3">
      <Skeleton className="h-8 w-40" />
      <Skeleton className="h-4 w-72 max-w-full" />
      <Skeleton className="h-32 w-full" />
    </div>
  );
}

export function AppShell({ children }: { children: ReactNode }) {
  const { data: user, error, refetch, isRefetching } = useMe();

  let content: ReactNode;
  if (user) {
    content = children;
  } else if (error && !isUnauthenticated(error)) {
    content = (
      <div role="alert" className="flex flex-col items-start gap-3">
        <p>We couldn&apos;t load your account.</p>
        <Button onClick={() => void refetch()} disabled={isRefetching}>
          Try again
        </Button>
      </div>
    );
  } else {
    content = <ShellSkeleton />;
  }

  return (
    <main className="mx-auto flex w-full max-w-6xl flex-1 flex-col px-4 py-8 sm:py-10">
      {content}
    </main>
  );
}
