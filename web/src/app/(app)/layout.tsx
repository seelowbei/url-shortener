import { NuqsAdapter } from "nuqs/adapters/next/app";

import { AppShell } from "@/components/app-shell";
import { StagingBanner } from "@/components/staging-banner";

export default function AppLayout({ children }: LayoutProps<"/">) {
  return (
    <NuqsAdapter>
      <StagingBanner />
      <AppShell>{children}</AppShell>
    </NuqsAdapter>
  );
}
