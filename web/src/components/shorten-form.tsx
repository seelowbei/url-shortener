"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { ChevronDown } from "lucide-react";
import { useId, useState } from "react";
import { useForm } from "react-hook-form";

import { AuthField, FormAlert } from "@/components/auth/form-parts";
import { CopyButton } from "@/components/copy-button";
import { Button } from "@/components/ui/button";
import { FieldGroup } from "@/components/ui/field";
import { useCreateLink, type Link } from "@/lib/api/hooks";
import { applyApiError } from "@/lib/form-errors";
import { cn } from "@/lib/utils";
import {
  shortenSchema,
  type ShortenInput,
  type ShortenValues,
} from "@/lib/validation";

const FIELD_LABELS = { url: "URL", alias: "Alias" } as const;

export function ShortenForm() {
  const id = useId();
  const createLink = useCreateLink();
  const [showAlias, setShowAlias] = useState(false);
  const [created, setCreated] = useState<Link | null>(null);
  const {
    register,
    handleSubmit,
    setError,
    reset,
    formState: { errors, isSubmitting },
  } = useForm<ShortenInput, unknown, ShortenValues>({
    resolver: zodResolver(shortenSchema),
    defaultValues: { url: "" },
  });

  const onSubmit = handleSubmit(async ({ url, alias }) => {
    try {
      const link = await createLink.mutateAsync(
        alias ? { url, alias } : { url },
      );
      setCreated(link);
      setShowAlias(false);
      reset();
    } catch (error) {
      applyApiError(error, setError, FIELD_LABELS);
    }
  });

  const aliasId = `${id}-alias`;

  return (
    <div className="flex w-full flex-col gap-6">
      <form onSubmit={onSubmit} noValidate>
        <FieldGroup>
          <FormAlert message={errors.root?.server?.message} />
          <AuthField
            id={`${id}-url`}
            label="Long URL"
            type="url"
            inputMode="url"
            autoComplete="url"
            spellCheck={false}
            placeholder="https://example.com/a/long/path"
            error={errors.url?.message}
            {...register("url")}
          />
          <div className="flex flex-col gap-3">
            <Button
              type="button"
              variant="ghost"
              size="sm"
              className="self-start"
              aria-expanded={showAlias}
              aria-controls={showAlias ? aliasId : undefined}
              onClick={() => setShowAlias((shown) => !shown)}
            >
              Custom alias
              <ChevronDown
                aria-hidden="true"
                className={cn(
                  "transition-transform",
                  showAlias && "rotate-180",
                )}
              />
            </Button>
            {showAlias && (
              <AuthField
                id={aliasId}
                label="Alias (optional)"
                autoComplete="off"
                autoCapitalize="none"
                spellCheck={false}
                description="3 to 30 letters, digits, dashes or underscores. Case-sensitive."
                error={errors.alias?.message}
                {...register("alias", { shouldUnregister: true })}
              />
            )}
          </div>
          <Button type="submit" size="lg" disabled={isSubmitting}>
            {isSubmitting ? "Shortening…" : "Shorten"}
          </Button>
        </FieldGroup>
      </form>
      <div aria-live="polite">
        {created && <ShortenResult link={created} />}
      </div>
    </div>
  );
}

function ShortenResult({ link }: { link: Link }) {
  return (
    <div className="flex flex-col gap-3 rounded-xl border border-primary/25 bg-secondary/60 p-4">
      <p className="text-sm font-medium text-secondary-foreground">
        Your short link
      </p>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <a
          href={link.short_url}
          target="_blank"
          rel="noopener noreferrer"
          className="font-mono text-lg font-semibold break-all text-primary underline-offset-4 hover:underline"
        >
          {link.short_url}
        </a>
        <CopyButton value={link.short_url} />
      </div>
      <p className="truncate text-sm text-muted-foreground">
        → {link.destination_url}
      </p>
    </div>
  );
}
