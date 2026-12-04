"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useState } from "react";
import { useForm } from "react-hook-form";

import { AuthCard, AuthField, FormAlert } from "@/components/auth/form-parts";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { ApiError } from "@/lib/api/errors";
import { useRequestPasswordReset } from "@/lib/api/hooks";
import { apiErrorMessage } from "@/lib/form-errors";
import {
  forgotPasswordSchema,
  type ForgotPasswordValues,
} from "@/lib/validation";

export const RESET_SENT_MESSAGE =
  "If an account exists for that email, we've sent a reset link. It expires in 15 minutes.";

function blocksConfirmation(error: unknown): boolean {
  return (
    error instanceof ApiError &&
    (error.status === 429 || error.code === "network_error")
  );
}

export function ForgotPasswordForm({ email }: { email: string }) {
  const requestReset = useRequestPasswordReset();
  const [sent, setSent] = useState(false);
  const {
    register,
    handleSubmit,
    setError,
    formState: { errors, isSubmitting },
  } = useForm<ForgotPasswordValues>({
    resolver: zodResolver(forgotPasswordSchema),
    defaultValues: { email },
  });

  const onSubmit = handleSubmit(async (values) => {
    try {
      await requestReset.mutateAsync(values);
    } catch (error) {
      if (blocksConfirmation(error)) {
        setError("root.server", {
          type: "server",
          message: apiErrorMessage(error),
        });
        return;
      }
    }
    setSent(true);
  });

  return (
    <AuthCard
      title="Forgot password"
      description="Enter your email and we'll send you a link to choose a new password."
      footer={
        <p>
          Remembered it?{" "}
          <Link
            href="/login"
            className="font-medium text-foreground underline underline-offset-4"
          >
            Log in
          </Link>
        </p>
      }
    >
      {sent ? (
        <div className="flex flex-col gap-4">
          <p role="status" className="text-sm">
            {RESET_SENT_MESSAGE}
          </p>
          <Button
            type="button"
            variant="outline"
            onClick={() => setSent(false)}
          >
            Send another link
          </Button>
        </div>
      ) : (
        <form onSubmit={onSubmit} noValidate>
          <FieldGroup>
            <FormAlert message={errors.root?.server?.message} />
            <AuthField
              id="forgot-email"
              label="Email"
              type="email"
              autoComplete="email"
              inputMode="email"
              spellCheck={false}
              error={errors.email?.message}
              {...register("email")}
            />
            <Button type="submit" disabled={isSubmitting}>
              {isSubmitting ? "Sending…" : "Send reset link"}
            </Button>
          </FieldGroup>
        </form>
      )}
    </AuthCard>
  );
}
