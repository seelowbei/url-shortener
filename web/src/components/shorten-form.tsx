"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { ChevronDown, Link2 } from "lucide-react";
import { useId, useState } from "react";
import { useForm } from "react-hook-form";

import { AuthField, FormAlert } from "@/components/auth/form-parts";
import { CopyButton } from "@/components/copy-button";
import { Button } from "@/components/ui/button";
import {
  Field,
  FieldError,
  FieldGroup,
  FieldLabel,
} from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { useCreateLink, useMe, type Link } from "@/lib/api/hooks";
import { applyApiError } from "@/lib/form-errors";
import { cn, formatDateTime } from "@/lib/utils";
import {
  shortenSchema,
  type ShortenInput,
  type ShortenValues,
} from "@/lib/validation";

const FIELD_LABELS = { url: "URL", alias: "Alias" } as const;

export function ShortenForm() {
  const id = useId();
  const createLink = useCreateLink();
  const { data: user } = useMe();
  const [showAlias, setShowAlias] = useState(false);
  const [analytics, setAnalytics] = useState(false);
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
      const link = await createLink.mutateAsync({
        url,
        ...(alias && { alias }),
        ...(user && { analytics_enabled: analytics }),
      });
      setCreated(link);
      setShowAlias(false);
      setAnalytics(false);
      reset();
    } catch (error) {
      applyApiError(error, setError, FIELD_LABELS);
    }
  });

  const aliasId = `${id}-alias`;
  const analyticsId = `${id}-analytics`;
  const urlId = `${id}-url`;
  const urlErrorId = `${urlId}-error`;

  return (
    <div className="flex w-full flex-col gap-4">
      <form onSubmit={onSubmit} noValidate>
        <FieldGroup className="gap-4">
          <FormAlert message={errors.root?.server?.message} />
          <Field data-invalid={errors.url ? true : undefined}>
            <FieldLabel htmlFor={urlId}>Long URL</FieldLabel>
            <div className="flex flex-col gap-2 sm:flex-row">
              <div className="relative min-w-0 flex-1">
                <Link2
                  aria-hidden="true"
                  className="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-muted-foreground"
                />
                <Input
                  id={urlId}
                  type="url"
                  inputMode="url"
                  autoComplete="url"
                  spellCheck={false}
                  placeholder="https://example.com/a/long/path"
                  aria-invalid={errors.url ? true : undefined}
                  aria-describedby={errors.url ? urlErrorId : undefined}
                  className="h-11 pl-10"
                  {...register("url")}
                />
              </div>
              <Button
                type="submit"
                size="lg"
                className="h-11 sm:px-6"
                disabled={isSubmitting}
              >
                {isSubmitting ? "Shortening…" : "Shorten"}
              </Button>
            </div>
            <FieldError id={urlErrorId}>{errors.url?.message}</FieldError>
          </Field>
          {user && (
            <div className="flex items-center gap-3">
              <Switch
                id={analyticsId}
                checked={analytics}
                onCheckedChange={setAnalytics}
                aria-describedby={`${analyticsId}-description`}
              />
              <div className="flex flex-col gap-0.5">
                <Label htmlFor={analyticsId}>Track clicks</Label>
                <p
                  id={`${analyticsId}-description`}
                  className="text-sm text-muted-foreground"
                >
                  Record clicks, referrers, countries and devices for this link.
                  {user.tracked_links_limit !== null &&
                    ` Up to ${user.tracked_links_limit} links can have it on.`}
                </p>
              </div>
            </div>
          )}
          <div className="flex flex-col gap-3">
            <Button
              type="button"
              variant="ghost"
              size="sm"
              className="self-start text-muted-foreground"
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
    <div className="flex flex-col gap-2 rounded-xl border border-primary/25 bg-secondary/60 p-3 pl-4">
      <p className="text-xs font-medium tracking-wider text-secondary-foreground uppercase">
        Your short link
      </p>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <a
          href={link.short_url}
          target="_blank"
          rel="noopener noreferrer"
          className="min-w-0 font-mono text-base font-semibold break-all text-primary underline-offset-4 hover:underline"
        >
          {link.short_url}
        </a>
        <CopyButton value={link.short_url} />
      </div>
      <p className="truncate text-sm text-muted-foreground">
        → {link.destination_url}
      </p>
      {link.expires_at && (
        <p className="text-sm text-muted-foreground">
          Expires{" "}
          <time dateTime={link.expires_at}>
            {formatDateTime(link.expires_at)}
          </time>
          . Sign up to keep your links.
        </p>
      )}
    </div>
  );
}
