"use client";

import Link from "next/link";
import { useState } from "react";
import { toast } from "sonner";

import { FormAlert } from "@/components/auth/form-parts";
import { GoogleButton } from "@/components/auth/google-button";
import { useGoogleLogin } from "@/lib/api/hooks";
import { forgotPasswordPath } from "@/lib/auth-next";
import { apiErrorMessage } from "@/lib/form-errors";

const PASSWORD_REMOVED_TOAST = "password-removed";

function showPasswordRemovedNotice(email: string) {
  toast(
    <p>
      Your account is now linked to Google, and your old password was removed.
      To log in with a password again, use{" "}
      <Link
        href={forgotPasswordPath(email)}
        onClick={() => toast.dismiss(PASSWORD_REMOVED_TOAST)}
        className="font-medium underline underline-offset-4"
      >
        Forgot password
      </Link>
      .
    </p>,
    { id: PASSWORD_REMOVED_TOAST, duration: Infinity, closeButton: true },
  );
}

export function GoogleLogin({
  legalAccepted = false,
}: {
  legalAccepted?: boolean;
}) {
  const googleLogin = useGoogleLogin();
  const [error, setError] = useState<string>();

  async function onCredential(credential: string) {
    setError(undefined);
    try {
      const session = await googleLogin.mutateAsync({
        credential,
        legalAccepted,
      });
      if (session.password_removed) showPasswordRemovedNotice(session.email);
    } catch (failure) {
      setError(apiErrorMessage(failure));
    }
  }

  return (
    <GoogleButton onCredential={onCredential}>
      <FormAlert message={error} />
      <div className="flex items-center gap-3 text-xs text-muted-foreground uppercase">
        <span className="h-px flex-1 bg-border" />
        or
        <span className="h-px flex-1 bg-border" />
      </div>
    </GoogleButton>
  );
}
