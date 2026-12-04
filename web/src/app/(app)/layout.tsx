import { NuqsAdapter } from "nuqs/adapters/next/app";

import { AppShell } from "@/components/app-shell";

export default function AppLayout({ children }: LayoutProps<"/">) {
  return (
    <NuqsAdapter>
      <AppShell>{children}</AppShell>
    </NuqsAdapter>
  );
}
