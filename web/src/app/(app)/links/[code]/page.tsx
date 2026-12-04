import type { Metadata } from "next";

import { LinkDetailPage } from "@/components/link-detail/link-detail";

export const instant = false;

export const metadata: Metadata = { title: "Link | URL Shortener" };

export default function LinkPage() {
  return <LinkDetailPage />;
}
