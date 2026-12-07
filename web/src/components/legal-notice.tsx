import { legalUrls } from "@/lib/legal";

const linkClassName =
  "font-medium text-foreground underline underline-offset-4";

export function LegalNotice({ action }: { action: string }) {
  const urls = legalUrls();
  if (!urls) return null;

  return (
    <p className="text-center text-xs text-muted-foreground">
      By {action}, you confirm that you are 18 or over and agree to the{" "}
      <a
        href={urls.terms}
        className={linkClassName}
        target="_blank"
        rel="noreferrer"
      >
        Terms of use
      </a>{" "}
      and the{" "}
      <a
        href={urls.privacy}
        className={linkClassName}
        target="_blank"
        rel="noreferrer"
      >
        Privacy policy
      </a>
      .
    </p>
  );
}
