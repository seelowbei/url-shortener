"use client";

import { ChevronLeft, ChevronRight, Plus } from "lucide-react";
import Link from "next/link";
import { parseAsInteger, useQueryState } from "nuqs";

import { LinksSkeleton } from "@/components/links-skeleton";
import { LinksTable } from "@/components/links-table";
import { Button } from "@/components/ui/button";
import { useLinks, type LinkPage } from "@/lib/api/hooks";
import { cn } from "@/lib/utils";

function usePage() {
  const [param, setParam] = useQueryState(
    "page",
    parseAsInteger
      .withDefault(1)
      .withOptions({ history: "push", scroll: true }),
  );
  const page = Math.max(1, param);
  const setPage = (next: number) => void setParam(next === 1 ? null : next);
  return [page, setPage] as const;
}

export function LinksDashboard() {
  const [page, setPage] = usePage();
  const { data, error, refetch, isRefetching, isPlaceholderData } =
    useLinks(page);

  let content;
  if (data && data.meta.count === 0) {
    content = <EmptyState />;
  } else if (data && data.data.length === 0) {
    content = (
      <div className="flex flex-col items-start gap-3">
        <p>There are no links on this page.</p>
        <Button variant="outline" onClick={() => setPage(1)}>
          Go to page 1
        </Button>
      </div>
    );
  } else if (data) {
    content = (
      <div
        aria-busy={isPlaceholderData}
        className={cn(
          "flex flex-col gap-4 transition-opacity",
          isPlaceholderData && "opacity-60",
        )}
      >
        <LinksTable links={data.data} />
        <Pager
          meta={data.meta}
          loading={isPlaceholderData}
          onPageChange={setPage}
        />
      </div>
    );
  } else if (error) {
    content = (
      <div role="alert" className="flex flex-col items-start gap-3">
        <p>We couldn&apos;t load your links.</p>
        <Button onClick={() => void refetch()} disabled={isRefetching}>
          Try again
        </Button>
      </div>
    );
  } else {
    content = <LinksSkeleton />;
  }

  return (
    <div className="flex flex-col gap-6">
      <div className="flex flex-wrap items-end justify-between gap-4">
        <div className="flex flex-col gap-1">
          <h1 className="text-3xl font-bold tracking-tight">Your links</h1>
          {data && data.meta.count > 0 && (
            <p className="text-muted-foreground">
              Open a link to edit it, disable it or get its QR code.
            </p>
          )}
        </div>
        {data && data.meta.count > 0 && <NewLinkButton />}
      </div>
      {content}
    </div>
  );
}

function NewLinkButton() {
  return (
    <Button asChild>
      <Link href="/">
        <Plus aria-hidden="true" />
        New link
      </Link>
    </Button>
  );
}

function EmptyState() {
  return (
    <section
      aria-labelledby="no-links"
      className="flex max-w-2xl flex-col items-start gap-4 rounded-2xl border bg-card p-5 shadow-lg shadow-black/5 sm:p-6 dark:shadow-black/30"
    >
      <div className="flex flex-col gap-1">
        <h2 id="no-links" className="text-lg font-semibold">
          No links yet
        </h2>
        <p className="text-muted-foreground">
          Links you shorten will show up here.
        </p>
      </div>
      <NewLinkButton />
    </section>
  );
}

function Pager({
  meta,
  loading,
  onPageChange,
}: {
  meta: LinkPage["meta"];
  loading: boolean;
  onPageChange: (page: number) => void;
}) {
  if (meta.pages <= 1) return null;

  return (
    <nav
      aria-label="Pagination"
      className="flex items-center justify-between gap-3"
    >
      <Button
        variant="outline"
        disabled={loading || meta.page <= 1}
        onClick={() => onPageChange(meta.page - 1)}
      >
        <ChevronLeft aria-hidden="true" />
        Previous
      </Button>
      <p className="text-sm text-muted-foreground" aria-live="polite">
        Page {meta.page} of {meta.pages}
      </p>
      <Button
        variant="outline"
        disabled={loading || meta.page >= meta.pages}
        onClick={() => onPageChange(meta.page + 1)}
      >
        Next
        <ChevronRight aria-hidden="true" />
      </Button>
    </nav>
  );
}
