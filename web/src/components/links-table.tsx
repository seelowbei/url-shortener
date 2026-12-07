"use client";

import NextLink from "next/link";
import { useRouter } from "next/navigation";
import type { MouseEvent } from "react";

import { CopyButton } from "@/components/copy-button";
import { LinkStatusBadge } from "@/components/link-status-badge";
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import type { Link } from "@/lib/api/hooks";
import { displayUrl, formatDateTime, formatNumber } from "@/lib/utils";

function linkPath(link: Link) {
  return `/links/${encodeURIComponent(link.code)}`;
}

function useOpenLink() {
  const router = useRouter();
  return (link: Link) => (event: MouseEvent) => {
    if ((event.target as Element).closest("a, button")) return;
    router.push(linkPath(link));
  };
}

function ShortLink({ link }: { link: Link }) {
  return (
    <div className="flex min-w-0 items-center gap-2">
      <NextLink
        href={linkPath(link)}
        className="min-w-0 font-mono font-medium break-all underline-offset-4 hover:text-primary hover:underline"
      >
        {displayUrl(link.short_url)}
      </NextLink>
      <CopyButton
        value={link.short_url}
        label="Copy short URL"
        iconOnly
        className="shrink-0"
      />
    </div>
  );
}

function Created({ link }: { link: Link }) {
  return (
    <time dateTime={link.created_at}>{formatDateTime(link.created_at)}</time>
  );
}

function LinkCard({
  link,
  onClick,
}: {
  link: Link;
  onClick: (event: MouseEvent) => void;
}) {
  return (
    <li
      className="flex cursor-pointer flex-col gap-2 rounded-xl border bg-card p-4 text-sm transition-colors hover:border-primary/40"
      onClick={onClick}
    >
      <div className="flex items-center justify-between gap-2">
        <ShortLink link={link} />
        <LinkStatusBadge status={link.status} />
      </div>
      <p
        className="truncate text-muted-foreground"
        title={link.destination_url}
      >
        {link.destination_url}
      </p>
      <p className="text-muted-foreground">
        {formatNumber(link.clicks_count)}{" "}
        {link.clicks_count === 1 ? "click" : "clicks"} · <Created link={link} />
      </p>
    </li>
  );
}

export function LinksTable({ links }: { links: Link[] }) {
  const open = useOpenLink();

  return (
    <>
      <div className="hidden overflow-hidden rounded-2xl border bg-card shadow-lg shadow-black/5 md:block dark:shadow-black/30">
        <Table className="table-fixed">
          <TableHeader className="bg-muted/50">
            <TableRow className="hover:bg-transparent">
              <TableHead className="w-64 lg:w-80">Short URL</TableHead>
              <TableHead>Destination</TableHead>
              <TableHead className="w-20 text-right">Clicks</TableHead>
              <TableHead className="w-48">Created</TableHead>
              <TableHead className="w-28">Status</TableHead>
            </TableRow>
          </TableHeader>
          <TableBody>
            {links.map((link) => (
              <TableRow
                key={link.code}
                className="cursor-pointer hover:bg-secondary/50"
                onClick={open(link)}
              >
                <TableCell className="whitespace-normal">
                  <ShortLink link={link} />
                </TableCell>
                <TableCell
                  className="truncate text-muted-foreground"
                  title={link.destination_url}
                >
                  {link.destination_url}
                </TableCell>
                <TableCell className="text-right font-semibold tabular-nums">
                  {formatNumber(link.clicks_count)}
                </TableCell>
                <TableCell className="text-muted-foreground">
                  <Created link={link} />
                </TableCell>
                <TableCell>
                  <LinkStatusBadge status={link.status} />
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </div>
      <ul aria-label="Links" className="flex flex-col gap-3 md:hidden">
        {links.map((link) => (
          <LinkCard key={link.code} link={link} onClick={open(link)} />
        ))}
      </ul>
    </>
  );
}
