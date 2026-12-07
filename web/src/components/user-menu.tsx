"use client";

import {
  ChevronDownIcon,
  LogOutIcon,
  SettingsIcon,
  UserIcon,
} from "lucide-react";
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
          className="max-w-56 min-w-0 shrink"
        >
          <UserIcon aria-hidden="true" className="sm:hidden" />
          <span className="hidden truncate sm:block">{user.email}</span>
          <ChevronDownIcon aria-hidden="true" />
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
