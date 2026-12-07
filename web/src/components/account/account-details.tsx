"use client";

import Link from "next/link";

import { ChangePasswordForm } from "@/components/account/change-password-form";
import { DeleteAccountDialog } from "@/components/account/delete-account-dialog";
import { useMe } from "@/lib/api/hooks";
import { forgotPasswordPath } from "@/lib/auth-next";

export function AccountDetails() {
  const { data: user } = useMe();
  if (!user) return null;

  return (
    <div className="flex max-w-xl flex-col gap-8">
      <div className="flex flex-col gap-1">
        <h1 className="text-3xl font-bold tracking-tight">Account</h1>
        <p className="text-muted-foreground">{user.email}</p>
      </div>
      <section
        aria-labelledby="change-password-heading"
        className="flex flex-col gap-3 rounded-2xl border bg-card p-5"
      >
        <h2 id="change-password-heading" className="font-medium">
          Change password
        </h2>
        {user.has_password ? (
          <ChangePasswordForm />
        ) : (
          <p className="text-sm text-muted-foreground">
            You sign in with Google.{" "}
            <Link
              href={forgotPasswordPath(user.email)}
              className="font-medium text-foreground underline underline-offset-4"
            >
              Set a password
            </Link>{" "}
            to log in with your email too.
          </p>
        )}
      </section>
      <section
        aria-labelledby="delete-account-heading"
        className="flex flex-col items-start gap-3 rounded-2xl border border-destructive/30 bg-destructive/5 p-5"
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
