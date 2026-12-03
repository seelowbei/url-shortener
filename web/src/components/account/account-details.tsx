"use client";

import { DeleteAccountDialog } from "@/components/account/delete-account-dialog";
import { useMe } from "@/lib/api/hooks";

export function AccountDetails() {
  const { data: user } = useMe();
  if (!user) return null;

  return (
    <div className="flex max-w-xl flex-col gap-8">
      <div className="flex flex-col gap-1">
        <h1 className="text-2xl font-semibold tracking-tight">Account</h1>
        <p className="text-muted-foreground">{user.email}</p>
      </div>
      <section
        aria-labelledby="delete-account-heading"
        className="flex flex-col items-start gap-3 rounded-xl p-4 ring-1 ring-destructive/30"
      >
        <h2 id="delete-account-heading" className="font-medium">
          Delete account
        </h2>
        <p className="text-sm text-muted-foreground">
          Permanently deletes your account and every link you created.
        </p>
        <DeleteAccountDialog user={user} />
      </section>
    </div>
  );
}
