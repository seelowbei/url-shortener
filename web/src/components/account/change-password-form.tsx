"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { toast } from "sonner";

import { AuthField, FormAlert } from "@/components/auth/form-parts";
import { Button } from "@/components/ui/button";
import { ApiError } from "@/lib/api/errors";
import { useChangePassword } from "@/lib/api/hooks";
import { applyApiError } from "@/lib/form-errors";
import {
  changePasswordSchema,
  PASSWORD_MIN_LENGTH,
  type ChangePasswordValues,
} from "@/lib/validation";

export function ChangePasswordForm() {
  const changePassword = useChangePassword();
  const {
    register,
    handleSubmit,
    setError,
    reset,
    formState: { errors, isSubmitting },
  } = useForm<ChangePasswordValues>({
    resolver: zodResolver(changePasswordSchema),
    defaultValues: { current_password: "", password: "" },
  });

  const onSubmit = handleSubmit(async (values) => {
    try {
      await changePassword.mutateAsync(values);
      reset();
      toast.success("Password changed. Other devices have been logged out.");
    } catch (error) {
      if (error instanceof ApiError && error.code === "confirmation_failed") {
        setError(
          "current_password",
          { type: "server", message: "Wrong password." },
          { shouldFocus: true },
        );
        return;
      }
      applyApiError(error, setError, { password: "New password" });
    }
  });

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <FormAlert message={errors.root?.server?.message} />
      <AuthField
        id="change-password-current"
        label="Current password"
        type="password"
        autoComplete="current-password"
        error={errors.current_password?.message}
        {...register("current_password")}
      />
      <AuthField
        id="change-password-new"
        label="New password"
        type="password"
        autoComplete="new-password"
        description={`At least ${PASSWORD_MIN_LENGTH} characters.`}
        error={errors.password?.message}
        {...register("password")}
      />
      <Button type="submit" className="self-start" disabled={isSubmitting}>
        {isSubmitting ? "Changing…" : "Change password"}
      </Button>
    </form>
  );
}
