"use client";

import { ArrowRight } from "lucide-react";
import Link from "next/link";
import type { ReactNode } from "react";

import { LinkStats } from "@/components/link-stats";
import { ShortenForm } from "@/components/shorten-form";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useLinks, useMe } from "@/lib/api/hooks";

export function Home({ landing }: { landing: ReactNode }) {
  const { data: user, isPending } = useMe();

  if (user) return <UserHome />;
  if (isPending) return <HomeSkeleton />;
  return landing;
}

function HomeSkeleton() {
  return (
    <main
      aria-busy="true"
      aria-label="Loading"
      className="mx-auto flex w-full max-w-2xl flex-1 flex-col gap-6 px-4 py-10 sm:py-16"
    >
      <Skeleton className="h-9 w-56" />
      <Skeleton className="h-40 w-full" />
    </main>
  );
}

function UserHome() {
  const { data } = useLinks(1);
  const hasLinks = Boolean(data && data.meta.count > 0);

  return (
    <main className="mx-auto flex w-full max-w-2xl flex-1 flex-col gap-6 px-4 py-10 sm:py-16">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="flex flex-col gap-1">
          <h1 className="text-3xl font-bold tracking-tight">Shorten a link</h1>
          <p className="text-muted-foreground">
            Paste a long URL to get a short link you can share.
          </p>
        </div>
        {hasLinks && (
          <Button variant="ghost" asChild>
            <Link href="/dashboard">
              All links
              <ArrowRight aria-hidden="true" />
            </Link>
          </Button>
        )}
      </div>
      {data && hasLinks && (
        <LinkStats count={data.meta.count} summary={data.summary} />
      )}
      <section
        aria-labelledby="new-link"
        className="rounded-2xl border bg-card p-5 shadow-xl shadow-black/5 sm:p-6 dark:shadow-black/40"
      >
        <h2 id="new-link" className="sr-only">
          New link
        </h2>
        <ShortenForm />
      </section>
    </main>
  );
}
