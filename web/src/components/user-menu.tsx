"use client";

import { ChevronDownIcon, LogOutIcon, SettingsIcon } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { isUnauthenticated } from "@/lib/api/errors";
import { useLogout, type User } from "@/lib/api/hooks";

export function UserMenu({ user }: { user: User }) {
  const logout = useLogout();
  const router = useRouter();

  async function onLogout() {
    try {
      await logout.mutateAsync();
    } catch (error) {
      if (!isUnauthenticated(error)) {
        toast.error("Couldn't log out. Try again.");
        return;
      }
    }
    router.replace("/login");
  }

  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button
          variant="ghost"
          aria-label={user.email}
          className="h-10 max-w-64 min-w-0 shrink gap-2.5 pr-2 pl-2 text-muted-foreground"
        >
          <span className="hidden truncate sm:block">{user.email}</span>
          <span
            aria-hidden="true"
            className="flex size-8 shrink-0 items-center justify-center rounded-full bg-primary text-[0.8rem] font-semibold text-primary-foreground uppercase"
          >
            {user.email.charAt(0)}
          </span>
          <ChevronDownIcon aria-hidden="true" className="hidden sm:block" />
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="min-w-48">
        <DropdownMenuLabel className="truncate font-normal text-muted-foreground">
          Signed in as {user.email}
        </DropdownMenuLabel>
        <DropdownMenuSeparator />
        <DropdownMenuItem asChild>
          <Link href="/account">
            <SettingsIcon aria-hidden="true" />
            Account
          </Link>
        </DropdownMenuItem>
        <DropdownMenuItem
          disabled={logout.isPending}
          onSelect={() => void onLogout()}
        >
          <LogOutIcon aria-hidden="true" />
          Log out
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
