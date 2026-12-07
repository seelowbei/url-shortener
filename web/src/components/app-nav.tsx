"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

import { useMe } from "@/lib/api/hooks";
import { cn } from "@/lib/utils";

const ITEMS = [
  { href: "/dashboard", label: "Links", match: ["/dashboard", "/links"] },
  { href: "/account", label: "Account", match: ["/account"] },
] as const;

export function AppNav() {
  const { data: user } = useMe();
  const pathname = usePathname();

  if (!user) return null;

  return (
    <nav aria-label="App" className="flex items-center gap-1">
      {ITEMS.map(({ href, label, match }) => {
        const current = match.some(
          (prefix) => pathname === prefix || pathname.startsWith(`${prefix}/`),
        );
        return (
          <Link
            key={href}
            href={href}
            aria-current={current ? "page" : undefined}
            className={cn(
              "rounded-lg px-3 py-1.5 text-sm font-medium text-muted-foreground transition-colors outline-none hover:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50",
              current && "bg-secondary text-secondary-foreground",
            )}
          >
            {label}
          </Link>
        );
      })}
    </nav>
  );
}
