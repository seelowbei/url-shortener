"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useForm, useWatch } from "react-hook-form";

import {
  AuthCard,
  AuthField,
  FormAlert,
  useRedirectWhenLoggedIn,
} from "@/components/auth/form-parts";
import { GoogleLogin } from "@/components/auth/google-login";
import { LegalNotice } from "@/components/legal-notice";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { useLogin } from "@/lib/api/hooks";
import { forgotPasswordPath, withNext } from "@/lib/auth-next";
import { applyApiError } from "@/lib/form-errors";
import { loginSchema, type LoginValues } from "@/lib/validation";

export function LoginForm({ next }: { next: string | null }) {
  const loggedIn = useRedirectWhenLoggedIn(next ?? "/dashboard");
  const login = useLogin();
  const {
    register,
    handleSubmit,
    setError,
    control,
    formState: { errors, isSubmitting },
  } = useForm<LoginValues>({
    resolver: zodResolver(loginSchema),
    defaultValues: { email: "", password: "" },
  });

  const email = useWatch({ control, name: "email" });

  const onSubmit = handleSubmit(async (values) => {
    try {
      await login.mutateAsync(values);
    } catch (error) {
      applyApiError(error, setError, { email: "Email", password: "Password" });
    }
  });

  return (
    <div className="flex w-full max-w-sm flex-col gap-4">
      <AuthCard
        title="Log in"
        description="Welcome back. Log in to manage your links."
        footer={
          <p>
            New here?{" "}
            <Link
              href={withNext("/signup", next)}
              className="font-medium text-foreground underline underline-offset-4"
            >
              Create an account
            </Link>
          </p>
        }
      >
        <div className="flex flex-col gap-4">
          <GoogleLogin />
          <form onSubmit={onSubmit} noValidate>
            <FieldGroup>
              <FormAlert message={errors.root?.server?.message} />
              <AuthField
                id="login-email"
                label="Email"
                type="email"
                autoComplete="email"
                inputMode="email"
                spellCheck={false}
                error={errors.email?.message}
                {...register("email")}
              />
              <AuthField
                id="login-password"
                label="Password"
                type="password"
                autoComplete="current-password"
                error={errors.password?.message}
                {...register("password")}
              />
              <Link
                href={forgotPasswordPath(email)}
                className="-mt-3 self-end text-sm text-muted-foreground underline underline-offset-4 hover:text-foreground"
              >
                Forgot password?
              </Link>
              <Button type="submit" disabled={isSubmitting || loggedIn}>
                {isSubmitting ? "Logging in…" : "Log in"}
              </Button>
            </FieldGroup>
          </form>
        </div>
      </AuthCard>
      <LegalNotice action="continuing with Google" />
    </div>
  );
}
