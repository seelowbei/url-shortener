"use client";

import Link from "next/link";

import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { UserMenu } from "@/components/user-menu";
import { useMe } from "@/lib/api/hooks";

export function HeaderAccount() {
  const { data: user, isPending } = useMe();

  if (user) {
    return (
      <nav aria-label="Account" className="flex min-w-0 items-center gap-1">
        <Button variant="ghost" asChild>
          <Link href="/dashboard">Dashboard</Link>
        </Button>
        <UserMenu user={user} />
      </nav>
    );
  }

  if (isPending) {
    return <Skeleton aria-hidden="true" className="h-8 w-32" />;
  }

  return (
    <nav aria-label="Account" className="flex items-center gap-1">
      <Button variant="ghost" asChild>
        <Link href="/login">Log in</Link>
      </Button>
      <Button asChild>
        <Link href="/signup">Sign up</Link>
      </Button>
    </nav>
  );
}
