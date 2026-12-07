import { FlaskConical } from "lucide-react";

export function StagingBanner({
  env = process.env.NEXT_PUBLIC_APP_ENV,
}: {
  env?: string;
}) {
  if (env !== "staging") return null;

  return (
    <p
      role="note"
      className="flex items-center justify-center gap-2 border-b border-brand-accent/30 bg-brand-accent/10 px-4 py-2 text-center text-sm"
    >
      <FlaskConical aria-hidden="true" className="size-4 shrink-0" />
      <span>
        <strong className="font-semibold">Staging.</strong> This is a test
        environment, not the live site. Links and accounts here may be deleted.
      </span>
    </p>
  );
}
