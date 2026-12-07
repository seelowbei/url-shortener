import Link from "next/link";
import { Suspense } from "react";

import { AppNav } from "@/components/app-nav";
import { HeaderAccount } from "@/components/header-account";
import { Logo } from "@/components/logo";
import { ThemeToggle } from "@/components/theme-toggle";

export function SiteHeader() {
  return (
    <header className="sticky top-0 z-40 border-b border-border/70 bg-background/80 backdrop-blur-md">
      <div className="mx-auto flex h-16 w-full max-w-6xl items-center justify-between gap-4 px-4">
        <div className="flex min-w-0 items-center gap-4 sm:gap-7">
          <Link
            href="/"
            className="inline-flex shrink-0 rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/50"
          >
            <Logo />
          </Link>
          <Suspense fallback={null}>
            <AppNav />
          </Suspense>
        </div>
        <div className="flex min-w-0 items-center gap-1">
          <HeaderAccount />
          <ThemeToggle />
        </div>
      </div>
    </header>
  );
}
