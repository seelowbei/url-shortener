import Link from "next/link";

import { HeaderAccount } from "@/components/header-account";
import { Logo } from "@/components/logo";

export function SiteHeader() {
  return (
    <header className="flex items-center justify-between gap-4 p-4">
      <Link
        href="/"
        className="inline-flex shrink-0 rounded-md outline-none focus-visible:ring-3 focus-visible:ring-ring/50"
      >
        <Logo />
      </Link>
      <HeaderAccount />
    </header>
  );
}
