import type { Metadata } from "next";

import { LinksDashboard } from "@/components/links-dashboard";

export const instant = false;

export const metadata: Metadata = { title: "Links | URL Shortener" };

export default function LinksPage() {
  return <LinksDashboard />;
}
