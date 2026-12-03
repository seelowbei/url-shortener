"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { toast } from "sonner";

import { AuthField, FormAlert } from "@/components/auth/form-parts";
import { GoogleButton } from "@/components/auth/google-button";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { ApiError } from "@/lib/api/errors";
import {
  useDeleteAccount,
  type AccountConfirmation,
  type User,
} from "@/lib/api/hooks";
import { apiErrorMessage } from "@/lib/form-errors";
import {
  deleteAccountSchema,
  type DeleteAccountValues,
} from "@/lib/validation";

export const WRONG_GOOGLE_ACCOUNT_MESSAGE =
  "That isn't the Google account you signed up with.";

function isConfirmationFailed(error: unknown): boolean {
  return error instanceof ApiError && error.code === "confirmation_failed";
}

function CancelButton() {
  return (
    <DialogClose asChild>
      <Button type="button" variant="outline">
        Cancel
      </Button>
    </DialogClose>
  );
}

export function DeleteAccountDialog({ user }: { user: User }) {
  const router = useRouter();
  const deleteAccount = useDeleteAccount();
  const [googleError, setGoogleError] = useState<string>();
  const {
    register,
    handleSubmit,
    setError,
    reset,
    formState: { errors, isSubmitting },
  } = useForm<DeleteAccountValues>({
    resolver: zodResolver(deleteAccountSchema),
    defaultValues: { password: "" },
  });

  async function confirm(account: AccountConfirmation) {
    await deleteAccount.mutateAsync(account);
    toast.success("Your account was deleted.");
    router.replace("/");
  }

  const onSubmit = handleSubmit(async ({ password }) => {
    try {
      await confirm({ password });
    } catch (error) {
      if (isConfirmationFailed(error)) {
        setError(
          "password",
          { type: "server", message: "Wrong password." },
          { shouldFocus: true },
        );
      } else {
        setError("root.server", {
          type: "server",
          message: apiErrorMessage(error),
        });
      }
    }
  });

  async function onGoogleCredential(google_credential: string) {
    setGoogleError(undefined);
    try {
      await confirm({ google_credential });
    } catch (error) {
      setGoogleError(
        isConfirmationFailed(error)
          ? WRONG_GOOGLE_ACCOUNT_MESSAGE
          : apiErrorMessage(error),
      );
    }
  }

  function onOpenChange(open: boolean) {
    if (open) return;
    reset();
    setGoogleError(undefined);
  }

  return (
    <Dialog onOpenChange={onOpenChange}>
      <DialogTrigger asChild>
        <Button variant="destructive">Delete account</Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Delete your account?</DialogTitle>
          <DialogDescription>
            This deletes your account and every link you created. Those links
            stop redirecting. It can&apos;t be undone.
          </DialogDescription>
        </DialogHeader>
        {user.has_password ? (
          <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
            <FormAlert message={errors.root?.server?.message} />
            <AuthField
              id="delete-account-password"
              label="Current password"
              type="password"
              autoComplete="current-password"
              error={errors.password?.message}
              {...register("password")}
            />
            <DialogFooter>
              <CancelButton />
              <Button
                type="submit"
                variant="destructive"
                disabled={isSubmitting}
              >
                {isSubmitting ? "Deleting…" : "Delete account"}
              </Button>
            </DialogFooter>
          </form>
        ) : (
          <div className="flex flex-col gap-4">
            <p>Sign in with Google again to confirm.</p>
            <FormAlert message={googleError} />
            <GoogleButton onCredential={onGoogleCredential} />
            <DialogFooter>
              <CancelButton />
            </DialogFooter>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
