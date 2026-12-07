"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useForm } from "react-hook-form";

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
import { useSignup } from "@/lib/api/hooks";
import { withNext } from "@/lib/auth-next";
import { applyApiError } from "@/lib/form-errors";
import {
  PASSWORD_MIN_LENGTH,
  signupSchema,
  type SignupValues,
} from "@/lib/validation";

export function SignupForm({ next }: { next: string | null }) {
  const loggedIn = useRedirectWhenLoggedIn(next ?? "/dashboard");
  const signup = useSignup();
  const {
    register,
    handleSubmit,
    setError,
    formState: { errors, isSubmitting },
  } = useForm<SignupValues>({
    resolver: zodResolver(signupSchema),
    defaultValues: { email: "", password: "" },
  });

  const onSubmit = handleSubmit(async (values) => {
    try {
      await signup.mutateAsync(values);
    } catch (error) {
      applyApiError(error, setError, { email: "Email", password: "Password" });
    }
  });

  return (
    <AuthCard
      title="Create an account"
      description="Sign up to keep track of your links and their clicks."
      footer={
        <p>
          Already have an account?{" "}
          <Link
            href={withNext("/login", next)}
            className="font-medium text-foreground underline underline-offset-4"
          >
            Log in
          </Link>
        </p>
      }
    >
      <div className="flex flex-col gap-4">
        <GoogleLogin legalAccepted />
        <form onSubmit={onSubmit} noValidate>
          <FieldGroup>
            <FormAlert message={errors.root?.server?.message} />
            <AuthField
              id="signup-email"
              label="Email"
              type="email"
              autoComplete="email"
              inputMode="email"
              spellCheck={false}
              error={errors.email?.message}
              {...register("email")}
            />
            <AuthField
              id="signup-password"
              label="Password"
              type="password"
              autoComplete="new-password"
              minLength={PASSWORD_MIN_LENGTH}
              description={`At least ${PASSWORD_MIN_LENGTH} characters.`}
              error={errors.password?.message}
              {...register("password")}
            />
            <Button type="submit" disabled={isSubmitting || loggedIn}>
              {isSubmitting ? "Creating account…" : "Create account"}
            </Button>
          </FieldGroup>
        </form>
        <LegalNotice action="creating an account" />
      </div>
    </AuthCard>
  );
}
