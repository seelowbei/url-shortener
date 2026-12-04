import type { Metadata } from "next";

import { LinksDashboard } from "@/components/links-dashboard";

export const instant = false;

export const metadata: Metadata = { title: "Dashboard | URL Shortener" };

export default function DashboardPage() {
  return <LinksDashboard />;
}
