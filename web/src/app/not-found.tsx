import type { Metadata } from "next";
import Link from "next/link";

import { StatusPage } from "@/components/status-page";
import { Button } from "@/components/ui/button";

export const metadata: Metadata = { title: "Page not found | URL Shortener" };

export default function NotFound() {
  return (
    <StatusPage
      status="404"
      title="Page not found"
      detail="This page doesn't exist. Check the address, or head back to shorten a link."
    >
      <Button asChild>
        <Link href="/">Shorten a link</Link>
      </Button>
      <Button asChild variant="outline">
        <Link href="/dashboard">Your links</Link>
      </Button>
    </StatusPage>
  );
}
