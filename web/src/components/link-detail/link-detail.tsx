"use client";

import {
  ArrowLeft,
  CalendarDays,
  CornerDownRight,
  MousePointerClick,
} from "lucide-react";
import NextLink from "next/link";
import { useParams } from "next/navigation";

import { CopyButton } from "@/components/copy-button";
import { LinkAnalytics } from "@/components/link-detail/link-analytics";
import { DeleteLinkDialog } from "@/components/link-detail/delete-link-dialog";
import { EditDestinationForm } from "@/components/link-detail/edit-destination-form";
import { LinkQr } from "@/components/link-detail/link-qr";
import { LinkSettings } from "@/components/link-detail/link-settings";
import { LinkStatusBadge } from "@/components/link-status-badge";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { ApiError } from "@/lib/api/errors";
import { useLink, type Link } from "@/lib/api/hooks";
import { formatDateTime, formatNumber } from "@/lib/utils";

export function LinkDetailPage() {
  const { code } = useParams<{ code: string }>();
  return <LinkDetail code={code} />;
}

export function LinkDetail({ code }: { code: string }) {
  const { data: link, error, refetch, isRefetching } = useLink(code);

  let content;
  if (link) {
    content = <LinkSections link={link} />;
  } else if (error instanceof ApiError && error.status === 404) {
    content = (
      <div className="flex flex-col items-start gap-3">
        <h1 className="text-3xl font-bold tracking-tight">Link not found</h1>
        <p className="text-muted-foreground">
          This link doesn&apos;t exist, was deleted, or belongs to another
          account.
        </p>
      </div>
    );
  } else if (error) {
    content = (
      <div role="alert" className="flex flex-col items-start gap-3">
        <p>We couldn&apos;t load this link.</p>
        <Button onClick={() => void refetch()} disabled={isRefetching}>
          Try again
        </Button>
      </div>
    );
  } else {
    content = <LinkDetailSkeleton />;
  }

  return (
    <div className="flex flex-col gap-8">
      <NextLink
        href="/links"
        className="flex items-center gap-1 self-start text-sm text-muted-foreground hover:text-foreground"
      >
        <ArrowLeft aria-hidden="true" className="size-4" />
        Your links
      </NextLink>
      {content}
    </div>
  );
}

function LinkSections({ link }: { link: Link }) {
  return (
    <>
      <header className="flex flex-col gap-2">
        <div className="flex flex-wrap items-center gap-3">
          <h1 className="font-mono text-2xl font-bold tracking-tight break-all sm:text-3xl">
            {link.short_url}
          </h1>
          <LinkStatusBadge status={link.status} />
          <CopyButton value={link.short_url} label="Copy short URL" iconOnly />
        </div>
        <div className="flex items-start gap-2 text-sm text-muted-foreground">
          <CornerDownRight
            aria-hidden="true"
            className="mt-0.5 size-4 shrink-0"
          />
          <a
            href={link.destination_url}
            target="_blank"
            rel="noopener noreferrer"
            className="break-all underline-offset-4 hover:text-foreground hover:underline"
          >
            {link.destination_url}
          </a>
        </div>
        <p className="flex flex-wrap gap-x-5 gap-y-1 text-sm text-muted-foreground">
          <span className="flex items-center gap-1.5">
            <MousePointerClick aria-hidden="true" className="size-4" />
            <span>
              <span className="font-medium text-foreground tabular-nums">
                {formatNumber(link.clicks_count)}
              </span>{" "}
              {link.clicks_count === 1 ? "click" : "clicks"} all time
            </span>
          </span>
          <span className="flex items-center gap-1.5">
            <CalendarDays aria-hidden="true" className="size-4" />
            <span>
              Created{" "}
              <time dateTime={link.created_at}>
                {formatDateTime(link.created_at)}
              </time>
            </span>
          </span>
        </p>
      </header>
      {link.status === "flagged" && (
        <p
          role="status"
          className="rounded-lg border border-destructive/30 bg-destructive/5 px-3 py-2 text-sm text-destructive"
        >
          Google Safe Browsing flagged this destination as unsafe. Visitors see
          a warning before they can continue.
        </p>
      )}
      <LinkAnalytics
        code={link.code}
        analyticsEnabled={link.analytics_enabled}
      />
      <div className="grid gap-4 lg:grid-cols-3">
        <Section id="settings" title="Settings">
          <LinkSettings link={link} />
        </Section>
        <Section id="destination" title="Destination">
          <EditDestinationForm key={link.destination_url} link={link} />
        </Section>
        <Section id="qr" title="QR code">
          <LinkQr link={link} />
        </Section>
      </div>
      <section
        aria-labelledby="delete-link-heading"
        className="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-destructive/30 bg-destructive/5 p-5"
      >
        <div className="flex flex-col gap-1">
          <h2 id="delete-link-heading" className="font-semibold">
            Delete link
          </h2>
          <p className="text-sm text-muted-foreground">
            The short link stops working, and its code is never reused.
          </p>
        </div>
        <DeleteLinkDialog link={link} />
      </section>
    </>
  );
}

function Section({
  id,
  title,
  children,
}: {
  id: string;
  title: string;
  children: React.ReactNode;
}) {
  const headingId = `${id}-heading`;
  return (
    <section
      aria-labelledby={headingId}
      className="flex flex-col gap-3 rounded-2xl border bg-card p-5"
    >
      <h2 id={headingId} className="text-sm font-semibold">
        {title}
      </h2>
      {children}
    </section>
  );
}

function LinkDetailSkeleton() {
  return (
    <div
      aria-busy="true"
      aria-label="Loading link"
      className="flex flex-col gap-4"
    >
      <Skeleton className="h-24 w-full max-w-xl rounded-2xl" />
      <Skeleton className="h-60 w-full rounded-2xl" />
    </div>
  );
}
