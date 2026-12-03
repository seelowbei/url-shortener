import type { Metadata } from "next";

export const instant = false;

export const metadata: Metadata = { title: "Dashboard | URL Shortener" };

export default function DashboardPage() {
  return (
    <div className="flex flex-col gap-2">
      <h1 className="text-2xl font-semibold tracking-tight">Your links</h1>
      <p className="text-muted-foreground">
        Links you shorten while logged in will show up here.
      </p>
    </div>
  );
}
