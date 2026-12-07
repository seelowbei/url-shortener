# Frontend architecture

[← Spec overview](../../SPEC.md)

## Principles
- **Rails owns all business logic and auth.** Next.js is the UI. It has no database access and no auth library of its own. The Google Identity Services script only renders Google's button and hands its ID token to Rails.
- **Rendering is chosen per page:** public pages are rendered on the server for speed, SEO and link previews. The signed-in app fetches data in the browser through the `/api` rewrite.
- **Types come from the API contract,** never written by hand.
- **Server data lives in TanStack Query, UI state lives in the URL.** No global store.

## Routes (`/web/src/app`)
```
(marketing)/page.tsx          Landing + shorten form (anonymous OK); logged in: stats + shorten form
(auth)/layout.tsx             Centered card layout for login and sign-up
(auth)/login/page.tsx         Login
(auth)/signup/page.tsx        Sign up
(auth)/forgot-password/page.tsx    Ask for a reset email
(auth)/reset-password/page.tsx     Set a new password (token from the URL fragment)
(app)/layout.tsx              Signed-in shell: waits for `me`
(app)/links/page.tsx          Links table (paginated)
(app)/links/[code]/page.tsx   Link detail: analytics, settings, destination, QR, delete
(app)/account/page.tsx        Email, "Change password" and "Delete account"
not-found.tsx, error.tsx, loading.tsx (+ per-route loading.tsx skeletons)
proxy.ts
```
Short codes (`/:code`) never reach Next.js. They go to Rails on `SHORT_HOST`.

## Rendering and data fetching

| Page | Rendering | Data |
|---|---|---|
| Home | Static shell + client-side form; a logged-in user gets the home view | `POST /api/links` via a TanStack mutation; logged in, also `GET /api/links?page=1` for the stats |
| Login / signup | Static shell + client form (the `?next=` read streams in) | `POST /api/session` / `/api/registrations`, or `POST /api/auth/google` from the Google button. On success, set `me` to the returned user and go to `?next=` or `/` |
| Forgot / reset password | Static shell + client form | `POST /api/password_reset` / `PATCH /api/password_reset` |
| Links | Client | `GET /api/links?page=`, with `keepPreviousData` for smooth paging |
| Link detail | Client | `GET /api/links/:code`, `GET /api/links/:code/stats?range=`, QR `<img src="/api/links/:code/qr.svg">` |

**Rewrites** (`next.config.ts`): `/api/:path*` → `${API_ORIGIN}/api/:path*`. The browser only ever calls same-origin `/api/*`, so the session cookie is first-party and no CORS setup is needed. `src/proxy.ts` runs on `/api/*` first, in any casing of `/api` (the rewrite ignores case): it removes any `X-Client-Ip` and `X-Proxy-Token` the visitor sent and, when `API_PROXY_TOKEN` is set, sends the visitor's IP (the first `X-Forwarded-For` entry, which Vercel overwrites) and the token, so Rails can rate limit each visitor ([config](config.md)).

## API client
- `pnpm gen:api` runs `openapi-typescript ../api/swagger/v1/openapi.yaml -o src/lib/api/schema.d.ts`. The output is committed, and CI checks it's up to date ([testing and CI](delivery.md#testing-and-ci)).
- `src/lib/api/client.ts`: an `openapi-fetch` client with `credentials: "include"`. The contract's paths already start with `/api`, so the base URL is the page's own origin in the browser (same-origin `/api/*`, through the rewrite) and `API_ORIGIN` on the server. `unwrap()` returns the data or throws an `ApiError`.
- `src/lib/api/errors.ts`: `ApiError` (`status`, `code`, `message`, `fields`). Bodies in the API error shape keep their code. A non-JSON or empty error, or a non-JSON success, becomes `unexpected_response` with the HTTP status; a network failure becomes `network_error` with status 0. Aborts are passed through unchanged.
- `src/lib/api/hooks.ts`: TanStack Query hooks: `useMe`, `useLinks(page)`, `useLink(code)`, `useLinkStats(code, range)`, `useCreateLink`, `useUpdateLink`, `useDeleteLink`, `useLogin`, `useLogout`, `useSignup`, `useGoogleLogin`, `useRequestPasswordReset`, `useResetPassword`, `useChangePassword`, `useDeleteAccount`.
  - Query keys: `["me"]`, `["links", page]`, `["link", code]`, `["stats", code, range]`.
  - Mutations invalidate the affected keys. Disabling or enabling a link, or turning its analytics on or off, updates the UI immediately, before the server responds.
  - Stats queries use `staleTime: 60s`, matching the Rails cache.
- `src/lib/api/query-client.ts`: one QueryClient per server render and one in the browser (`src/components/query-provider.tsx`, in the root layout). Queries don't retry 4xx errors.
- **Global handling of 401:** on an `unauthenticated` error from any query or mutation, the QueryCache and MutationCache `onError` set the `me` query to `null` (so `useMe` gives `User | null`) and, only on `(app)` routes (`/links`, `/links/*`, `/account`), replace the page with `/login?next=<current path and query>`. `invalid_credentials` is shown on the login form. Login, sign-up and Google login set `me` to the returned user. A successful password reset or account deletion removes every query and sets `me` to `null`, because Rails ended all of the user's sessions. Logout, and a logout that gets `unauthenticated`, remove every other query and set `me` to `null` (not `queryClient.clear()`, which would leave mounted `useMe` observers showing the old user).

## Auth in the frontend
- `proxy.ts` (Next.js 16's name for middleware) also matches the `(app)` routes (`/links`, `/links/*`, `/account`), besides `/api` ([rewrites](#rendering-and-data-fetching)). If the session cookie (`__Host-session_id` in staging and production, `session_id` in development) is missing, it redirects (307) to `/login?next=<path and query>`; on those routes it doesn't forward the visitor's IP. This check is just for speed: Rails is the authority, and the 401 handling above catches expired sessions. Rails deletes a stale cookie on that 401, so the next navigation is redirected by `proxy.ts` without a round trip.
- `(app)/layout.tsx` loads `useMe` and shows a skeleton until it has loaded, or an error with "Try again" if it fails for a reason other than 401. Because the page only renders in the browser, every `(app)` page sets `export const instant = false`; otherwise Next.js reports it as a dropped segment in instant-navigation validation.
- The site header shows "Log in" and "Sign up" to logged-out visitors, and "Links" (`/links`) and "Account" tabs next to the logo plus the user menu (email and an initial avatar; "Account", "Log out") to logged-in users. Logging out calls `useLogout`, then goes to `/login`; a failure other than 401 shows a toast and stays put.
- Login and sign-up are client forms (`src/components/auth/`). A logged-in visitor is sent on to `?next=` or `/`, and that same redirect fires after a successful submit. They link to each other, keeping `?next=`.
- Server errors on the forms (`src/lib/form-errors.ts`): `fields` go onto the matching inputs with `setError` (prefixed with the field name, e.g. "Email has already been taken."); `invalid_credentials` → "Wrong email or password."; 429 → "Slow down — try again later."; `network_error` → a "couldn't reach the server" message; anything else → "Something went wrong. Try again." Form-level messages use `role="alert"`.
- **Google button** (`src/components/auth/google-button.tsx`) on login and sign-up, above the form with an "or" divider. It loads `https://accounts.google.com/gsi/client` with `next/script` (`afterInteractive`, only on those pages), calls `google.accounts.id.initialize({ client_id: NEXT_PUBLIC_GOOGLE_CLIENT_ID, callback, use_fedcm_for_button: true })` and `renderButton` (Google's own button, theme following next-themes). The callback sends `credential` with `useGoogleLogin`. It renders nothing unless `NEXT_PUBLIC_GOOGLE_CLIENT_ID` is set and the page's origin is one the OAuth client accepts (`https://console.cellow.space`, `https://console-staging.cellow.space`, `http://localhost:3001`; `GOOGLE_ORIGINS` in `src/lib/google.ts`), so PR previews, which share staging's env vars, don't show a button that Google would refuse. It also renders nothing if the script fails to load; the forms still work. When the response has `password_removed: true`, a sonner toast that stays until dismissed (`duration: Infinity`) shows the [linking notice](product.md#google-login) with a link to `/forgot-password?email=<email>`, and it's shown on the page the user lands on. `invalid_google_credential` → "Google sign-in failed. Try again."; `google_account_exists` → "An account with this email already exists. Log in with your password, or use Forgot password."; `google_unavailable` → "Google sign-in is unavailable right now. Use your email and password."
- **Agreement notice** (`src/components/legal-notice.tsx`): "By <action>, you confirm that you are 18 or over and agree to the Terms of use and the Privacy policy", linking `<NEXT_PUBLIC_LEGAL_BASE_URL>/terms` and `/privacy` in a new tab. Sign-up shows it under the form ("creating an account"), and it covers that page's Google button too. Login shows it below the card ("continuing with Google"), since a first Google login creates an account; a password login creates nothing. Hidden when the variable is unset ([recorded agreement](product.md#auth)).
- **Change password:** on the Account page when `me.has_password`: "Current password" (`autocomplete="current-password"`) and "New password" (`new-password`, sign-up's rules, and not the same as the current one). On 204 → clear the form and toast "Password changed. Other devices have been logged out." `confirmation_failed` → "Wrong password." on the current-password input. Without a password, the section says "You sign in with Google." and links to `/forgot-password?email=<email>` to add one.
- **Delete account:** the Account page's "Delete account" opens a Dialog that says what's deleted (the account and every link, which then stop redirecting) and that it can't be undone. If `me.has_password`, it asks for the current password (`autocomplete="current-password"`) and a red "Delete account" button; otherwise it shows the Google button, whose credential is sent as `google_credential`. On 204 → clear the queries as above, go to `/` and toast "Your account was deleted." `confirmation_failed` → "Wrong password." (or "That isn't the Google account you signed up with.").
- **Forgot password:** the login form has a "Forgot password?" link to `/forgot-password` (keeping the typed email in `?email=`). Submitting always shows "If an account exists for that email, we've sent a reset link. It expires in 15 minutes.", whatever the API says short of 429 or a network error.
- **Reset password:** `/reset-password` reads `token` from `location.hash` on mount, then removes the fragment with `history.replaceState`, so it doesn't stay in history or get copied with the URL. One "New password" field (`autocomplete="new-password"`, sign-up's rules). On 204 → toast "Password updated. Log in with your new password." and go to `/login`. `invalid_token`, or no token in the URL → "This link is invalid or has expired." with a link to `/forgot-password`. A logged-in visitor can still use both pages.
- Every page is sent with `Content-Security-Policy: frame-ancestors 'none'` and `X-Frame-Options: DENY` (`headers()` in `next.config.ts`), so no other site can frame the login or Account forms.
- `?next=` only accepts same-origin relative paths, to prevent open redirects: `safeNextPath()` in `src/lib/auth-redirect.ts` rejects anything that isn't a single-slash path (`//host`, backslashes, control characters, absolute URLs) and returns it normalized. `isAppPath()` and `loginPath()` live there too. The auth pages also drop a `next` that points at `/login` or `/signup` (`nextParam()` in `src/lib/auth-next.ts`).

## UI
- **Tailwind v4 + shadcn/ui** (Button, Input, Field, Label, Switch, Table, Dialog, DropdownMenu, Badge, Skeleton, Card, Separator, Chart, Sonner), plus **lucide-react** icons, **sonner** toasts and **next-themes** for system, light and dark mode.
- **Theme ("Midnight Neon"):** dark by default, with light and system in a header menu (next-themes, stored in `localStorage`). Colours are CSS variables in `src/app/globals.css`: violet primary and pink accent from the logo (`#A78BFA` / `#F472B6` on `#0B0B14` in dark, `#6D3FE0` / `#E8458F` on `#F7F6FB` in light), plus a `success` pair for the Active badge. Space Grotesk for headings, Inter for text, Geist Mono for short URLs.
- **Forms:** react-hook-form + zod.
  - The zod schemas in `src/lib/validation.ts` mirror the server's basic rules (URL format, alias pattern; sign-up: a valid email of at most 254 characters, a password of 12 characters to 72 bytes; login: both fields required; forgot password: a valid email; reset: the sign-up password rule). The server stays the source of truth.
  - An `ApiError.fields` from Rails is mapped onto the form with `setError`, so server validation messages appear next to the right input.
- **Charts** (shadcn chart on Recharts):
  - clicks over time: area chart
  - referrers and countries: horizontal bar lists
  - devices and browsers: donut charts
  - Each chart has an empty state ("No clicks yet") and a skeleton while loading.
- **URL state:** `range` (`7d|30d|90d`) and `page` live in search params, via `nuqs`. Views can be shared and survive a refresh, and the back button behaves.
- **Copy to clipboard** with toast feedback. QR download as SVG/PNG.
- **Staging banner** (`src/components/staging-banner.tsx`) when `NEXT_PUBLIC_APP_ENV=staging`, which covers staging and PR previews: a strip under the header on every page, "Staging. This is a test environment, not the live site. Links and accounts here may be deleted." Nothing renders in production or development. The footer shows `NEXT_PUBLIC_APP_VERSION` and links the terms of use and privacy policy. They are hosted on the `cellow.space` site, outside this repository, at `<NEXT_PUBLIC_LEGAL_BASE_URL>/terms` and `/privacy` ([config](config.md)), so their copy changes without a deploy of the app. The links are hidden when the variable is unset.
- **Accessibility:**
  - Every input has a label, focus is visible, and dialogs trap focus (Radix behavior).
  - Field errors and hints are linked to their input with `aria-describedby`, invalid inputs get `aria-invalid`, and the first invalid input gets focus. Inputs set `autocomplete` (`email`, `current-password`, `new-password`). Google's button has its own accessible name.
  - Charts get a visually hidden data table or `aria-label` summary.
  - `@axe-core/playwright` runs in the e2e test.
- **Home for a logged-in user:** `/` shows "Links" (`meta.count`), "Total clicks" and "Active" (`summary`) cards, shown once the user has a link, above the shorten form under "New link", plus an "All links" link to `/links`. While `me` loads it shows a skeleton; logged-out visitors get the landing page.
- **Responsive:** the links table turns into cards below `md`, and charts stack vertically.

## Errors, loading and empty states
- Route-level `loading.tsx` skeletons. `app/error.tsx` reports the error to Sentry and shows a "Try again" button that calls `retry()`, plus a link home. `app/not-found.tsx` is the branded 404 for unknown console paths and `notFound()`, linking to the shorten form and the links page. Both use `StatusPage`, which matches the Rails 404 and warning pages. `app/global-error.tsx` catches errors in the root layout.
- **Sentry** (`@sentry/nextjs`): `src/instrumentation-client.ts` (browser) and `src/instrumentation.ts` (Node.js and edge, plus `onRequestError` for server errors) share the options in `src/lib/sentry.ts`. Release from `version.txt`, environment from `NEXT_PUBLIC_APP_ENV`, `git_sha` tag; no user, IP, cookies, headers, bodies or query strings; tracing and Session Replay off. Off without `NEXT_PUBLIC_SENTRY_DSN`. `withSentryConfig` in `next.config.ts` uploads source maps during the Vercel build when `SENTRY_AUTH_TOKEN` is set (Production and Preview), deletes the client maps from the deploy, and only warns if the upload fails.
- `ApiError` → a user-facing message: 422 → field errors, 429 → "Slow down — try again later", 503 on stats → "Analytics temporarily unavailable" with retry.
- The links page (`/links`) only lists links; `next.config.ts` permanently redirects the old `/dashboard` there. A "New link" button beside the "Your links" heading goes to `/`; with no links, the empty state says "No links yet" with the same button.
- **Shorten form:** a logged-in user also gets a "Track clicks" switch (off by default, reset after each link), sent as `analytics_enabled`. When the user has a limit, its description says how many links can have it on, and a `tracking_limit_reached` error shows as the form alert. Anonymous visitors never see the switch; the landing page says their links expire after 7 days and that an account keeps them and adds stats, and their result shows when the link expires.
- **Link detail:** the header shows the short URL, status badge and copy button, the destination, and a stats line: "N clicks all time" (`clicks_count`) and the created date and time. Below it, the Analytics heading has the range picker on its right, above a grid of cards: the two totals (the clicks total labelled with its range, "Clicks, last 30 days"), clicks over time, top referrers, top countries, and devices and browsers as stacked bars with percentages. Settings, Destination and QR code sit in a row of cards under the analytics, then the delete card. Settings has two switches, "Redirect visitors" and "Analytics", both updated optimistically. A `tracking_limit_reached` error puts the Analytics switch back and explains the limit in a toast. With analytics off, the analytics panel says new clicks aren't recorded, above any stats already collected.

## Directory layout (`/web/src`)
```
app/                 routes (above)
components/ui/       shadcn components (generated, lightly customized)
components/auth/     LoginForm, SignupForm, GoogleButton, ForgotPasswordForm, ResetPasswordForm and their shared field, card and redirect parts
components/          app components: AppShell, SiteHeader, SiteFooter, AppNav, HeaderAccount, UserMenu, ThemeToggle, Logo, ShortenForm, Home, LinkStats, LinksDashboard, LinksTable (with LinkCard), LinkStatusBadge, StatsCharts, RangePicker, CopyButton, StatusPage, LegalNotice, StagingBanner
components/link-detail/   LinkDetail, LinkAnalytics, LinkSettings, EditDestinationForm, LinkQr, DeleteLinkDialog
components/account/  AccountDetails, ChangePasswordForm, DeleteAccountDialog
lib/api/             schema.d.ts (generated), client.ts, hooks.ts, errors.ts, query-client.ts
lib/auth-redirect.ts (app) route check and safe ?next= paths
lib/auth-next.ts     ?next= handling on the auth pages
lib/form-errors.ts   ApiError → form errors and messages
lib/validation.ts    zod schemas
lib/utils.ts         cn(), formatters
lib/qr.ts            QR SVG/PNG download
lib/google.ts        Google Identity Services script URL, allowed origins and types
lib/legal.ts         terms and privacy URLs from NEXT_PUBLIC_LEGAL_BASE_URL
lib/sentry.ts        Sentry options shared by the browser and the server
proxy.ts             forwards the visitor's IP to Rails on /api; checks the session cookie on (app) routes
test/                MSW server and handlers (typed from schema.d.ts), QueryClient and render test utils
e2e/                 Playwright specs
```

## Tooling
- pnpm, TypeScript `strict`, ESLint (`next/core-web-vitals`) + Prettier.
- Node version pinned in `.nvmrc` and in Vercel's settings.
