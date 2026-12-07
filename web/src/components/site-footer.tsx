const linkClassName =
  "inline-flex min-h-11 items-center hover:text-foreground hover:underline";

// The web app's own version, inlined at build time from version.txt (see next.config.ts).
// One template-literal text node, so the HTML contains "v0.1.0" verbatim for the smoke test.
export function SiteFooter({
  version = process.env.NEXT_PUBLIC_APP_VERSION,
  legalBaseUrl = process.env.NEXT_PUBLIC_LEGAL_BASE_URL,
}: {
  version?: string;
  legalBaseUrl?: string;
}) {
  return (
    <footer className="flex flex-wrap items-center justify-center gap-x-5 p-4 text-sm text-muted-foreground">
      {legalBaseUrl && (
        <>
          <a
            href={`${legalBaseUrl}/terms`}
            className={linkClassName}
            target="_blank"
            rel="noreferrer"
          >
            Terms of use
          </a>
          <a
            href={`${legalBaseUrl}/privacy`}
            className={linkClassName}
            target="_blank"
            rel="noreferrer"
          >
            Privacy policy
          </a>
        </>
      )}
      {version && <span className="font-mono">{`v${version}`}</span>}
    </footer>
  );
}
