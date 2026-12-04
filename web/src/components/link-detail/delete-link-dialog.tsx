"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import { toast } from "sonner";

import { FormAlert } from "@/components/auth/form-parts";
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
import { useDeleteLink, type Link } from "@/lib/api/hooks";
import { apiErrorMessage } from "@/lib/form-errors";

export function DeleteLinkDialog({ link }: { link: Link }) {
  const router = useRouter();
  const deleteLink = useDeleteLink(link.code);
  const [error, setError] = useState<string>();

  async function confirm() {
    setError(undefined);
    try {
      await deleteLink.mutateAsync();
      toast.success("Link deleted.");
      router.replace("/dashboard");
    } catch (failure) {
      setError(apiErrorMessage(failure));
    }
  }

  return (
    <Dialog onOpenChange={(open) => open || setError(undefined)}>
      <DialogTrigger asChild>
        <Button variant="destructive">Delete link</Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Delete this link?</DialogTitle>
          <DialogDescription>
            {link.short_url} stops redirecting and its code won&apos;t be
            reused. This can&apos;t be undone.
          </DialogDescription>
        </DialogHeader>
        <FormAlert message={error} />
        <DialogFooter>
          <DialogClose asChild>
            <Button type="button" variant="outline">
              Cancel
            </Button>
          </DialogClose>
          <Button
            variant="destructive"
            disabled={deleteLink.isPending}
            onClick={() => void confirm()}
          >
            {deleteLink.isPending ? "Deleting…" : "Delete link"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
