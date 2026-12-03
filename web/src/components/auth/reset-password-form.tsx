"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { useForm } from "react-hook-form";
import { toast } from "sonner";

import { AuthCard, AuthField, FormAlert } from "@/components/auth/form-parts";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { ApiError } from "@/lib/api/errors";
import { useResetPassword } from "@/lib/api/hooks";
import { applyApiError } from "@/lib/form-errors";
import {
  PASSWORD_MIN_LENGTH,
  resetPasswordSchema,
  type ResetPasswordValues,
} from "@/lib/validation";

export const INVALID_LINK_MESSAGE = "This link is invalid or has expired.";

function tokenFromHash(): string | null {
  return (
    new URLSearchParams(window.location.hash.slice(1)).get("token") || null
  );
}

function removeHash() {
  if (!window.location.hash) return;
  const { pathname, search } = window.location;
  window.history.replaceState(window.history.state, "", pathname + search);
}

export function ResetPasswordForm() {
  const router = useRouter();
  const resetPassword = useResetPassword();
  const [token, setToken] = useState(tokenFromHash);
  const {
    register,
    handleSubmit,
    setError,
    formState: { errors, isSubmitting },
  } = useForm<ResetPasswordValues>({
    resolver: zodResolver(resetPasswordSchema),
    defaultValues: { password: "" },
  });

  useEffect(removeHash, []);

  const onSubmit = handleSubmit(async ({ password }) => {
    if (!token) return;
    try {
      await resetPassword.mutateAsync({ token, password });
      toast.success("Password updated. Log in with your new password.");
      router.replace("/login");
    } catch (error) {
      if (error instanceof ApiError && error.code === "invalid_token") {
        setToken(null);
        return;
      }
      applyApiError(error, setError, { password: "Password" });
    }
  });

  return (
    <AuthCard
      title="Choose a new password"
      description="Pick a new password for your account."
      footer={
        <p>
          Back to{" "}
          <Link
            href="/login"
            className="font-medium text-foreground underline underline-offset-4"
          >
            Log in
          </Link>
        </p>
      }
    >
      {token === null ? (
        <div role="alert" className="flex flex-col gap-3 text-sm">
          <p>{INVALID_LINK_MESSAGE}</p>
          <Link
            href="/forgot-password"
            className="font-medium underline underline-offset-4"
          >
            Send a new link
          </Link>
        </div>
      ) : (
        <form onSubmit={onSubmit} noValidate>
          <FieldGroup>
            <FormAlert message={errors.root?.server?.message} />
            <AuthField
              id="reset-password"
              label="New password"
              type="password"
              autoComplete="new-password"
              description={`At least ${PASSWORD_MIN_LENGTH} characters.`}
              error={errors.password?.message}
              {...register("password")}
            />
            <Button type="submit" disabled={isSubmitting}>
              {isSubmitting ? "Saving…" : "Set new password"}
            </Button>
          </FieldGroup>
        </form>
      )}
    </AuthCard>
  );
}
