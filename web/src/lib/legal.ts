export type LegalUrls = { terms: string; privacy: string };

export function legalUrls(
  base = process.env.NEXT_PUBLIC_LEGAL_BASE_URL,
): LegalUrls | null {
  return base ? { terms: `${base}/terms`, privacy: `${base}/privacy` } : null;
}
