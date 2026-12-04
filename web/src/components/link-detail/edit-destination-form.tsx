"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { toast } from "sonner";

import { AuthField, FormAlert } from "@/components/auth/form-parts";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { useUpdateLink, type Link } from "@/lib/api/hooks";
import { applyApiError } from "@/lib/form-errors";
import { destinationSchema, type DestinationValues } from "@/lib/validation";

const FIELD_LABELS = { destination_url: "Destination URL" } as const;

export function EditDestinationForm({ link }: { link: Link }) {
  const updateLink = useUpdateLink(link.code);
  const {
    register,
    handleSubmit,
    setError,
    formState: { errors, isSubmitting, isDirty },
  } = useForm<DestinationValues>({
    resolver: zodResolver(destinationSchema),
    defaultValues: { destination_url: link.destination_url },
  });

  const onSubmit = handleSubmit(async ({ destination_url }) => {
    try {
      await updateLink.mutateAsync({ destination_url });
      toast.success("Destination updated.");
    } catch (error) {
      applyApiError(error, setError, FIELD_LABELS);
    }
  });

  return (
    <form onSubmit={onSubmit} noValidate>
      <FieldGroup>
        <FormAlert message={errors.root?.server?.message} />
        <AuthField
          id="destination-url"
          label="Destination URL"
          type="url"
          inputMode="url"
          autoComplete="url"
          spellCheck={false}
          error={errors.destination_url?.message}
          {...register("destination_url")}
        />
        <Button
          type="submit"
          className="self-start"
          disabled={isSubmitting || !isDirty}
        >
          {isSubmitting ? "Saving…" : "Save destination"}
        </Button>
      </FieldGroup>
    </form>
  );
}
