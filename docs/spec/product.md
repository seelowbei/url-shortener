# Product: features

[← Spec overview](../../SPEC.md)

What the app does and how each feature is accepted.

## Shorten a URL
- `POST /api/links` with `url`, an optional `alias` and, for logged-in users, an optional `analytics_enabled` (default `false`).
- Anonymous users can create links. Logged-in users' links belong to their account.
- An anonymous link expires 7 days after it was created (`expires_at` in the link body). From then on the redirect answers 404, and the hourly `PurgeExpiredLinksJob` hard-deletes the row. Its code becomes free again, so an expired code (an alias included) can later be issued for another destination. An account's link never expires.
- Clicks on anonymous links are never tracked: no `ClickJob`, no PostHog event and no `clicks_count` increment. Nobody owns them, so nobody could see the stats, and visitors to them send no data anywhere.
- An account's link is tracked only while its analytics switch (`analytics_enabled`) is on. It is off by default, set in the shorten form ("Track clicks", shown only to logged-in users) or later in the link's settings. While it's off the link is treated like an anonymous one: no `ClickJob`, no PostHog event, no `clicks_count` increment. Stats already recorded stay visible.
- A user can have analytics on for at most 3 live links at a time (deleted links don't count; disabled and flagged ones do). Turning it on for a fourth, at create or in settings, gets 422 `tracking_limit_reached` and nothing changes. Accounts whose email is listed in `UNLIMITED_TRACKING_EMAILS` (the project owner) have no limit. The user body's `tracked_links_limit` is `3`, or `null` when unlimited.
- URL rules: `http`/`https` only, max 2048 chars, has an ASCII host with no `%` in it (an IDN goes in as punycode), no username or password, does not point to the short domain itself (blocks redirect loops). Non-ASCII characters after the host are percent-encoded, and nothing else in the URL changes; the length limit applies to the result.
- Codes (generated and alias) are case-sensitive: `AbC` and `abc` are different links, and a lookup must match the exact case.
- Generated code: 7 random base62 chars. On a unique-index collision, retry up to 5 times.
- Alias: `[A-Za-z0-9_-]{3,30}`, unique (case-sensitive), not in the reserved list, which is compared ignoring case (`api`, `admin`, `login`, `signup`, `dashboard`, `stats`, `health`, `up`, …).
- Rate limit: 10 creates/min per IP for anonymous users, 60/min per user ID for logged-in users (Rails `rate_limit`). Over the limit → 429.
- Every new URL goes through the Safe Browsing check ([Safe Browsing](#malicious-url-check-google-safe-browsing-v4)) before it is saved.

**Accept:** a valid URL returns 201 with `{code, short_url, destination_url}`. An invalid URL returns 422 with field errors. An alias that is taken or reserved returns 422.

## Redirect
- `GET /:code` → `302 Found` to the destination with `Cache-Control: no-store`.
- Unknown, disabled or deleted code → branded 404 page in the app's colors, with the logo and a "Shorten a link" button linking to the web app (`APP_ORIGIN`).
- Flagged link ([Safe Browsing](#malicious-url-check-google-safe-browsing-v4)) → a warning interstitial instead of the redirect, with a "continue anyway" link.
- On a successful redirect of an account's link with analytics on, `ClickJob` is enqueued with the request metadata. Anonymous links and links with analytics off redirect without it. The redirect itself never writes to the `links` row and never calls PostHog. `ClickJob` increments `clicks_count` atomically, so the counter lags by under a second.
- Bot user agents (crawlers, link unfurlers) are redirected but not counted.

**Accept:** the redirect responds in under 20 ms p50 locally, and the job is enqueued with the correct payload (request spec).

## Auth
- Rails 8 authentication generator: email + password, plus a sign-up endpoint, password reset by email ([password reset](#password-reset)) and Google login ([Google login](#google-login)).
- `POST /api/registrations`, `POST /api/session`, `DELETE /api/session`, `GET /api/me`, `POST` / `PATCH /api/password_reset`, `POST /api/auth/google`, `PATCH /api/me/password`, `DELETE /api/me`.
- **Agreement:** there is no checkbox. Under the sign-up form, a notice says that by creating an account the person confirms they are 18 or over and agrees to the terms of use and the privacy policy (hosted outside this repo, [frontend](frontend.md)). The login page shows the same notice below its card, worded "by continuing with Google", since a first Google login creates an account. Agreeing is recorded in `users.legal_accepted_at` (below). Both notices are hidden when `NEXT_PUBLIC_LEGAL_BASE_URL` is unset.
- Email addresses: at most 254 characters, unique ignoring case.
- Passwords: at least 12 characters and at most 72 bytes (bcrypt's limit), no composition rules.
- Sessions expire 30 days after login, with no renewal. Rails rejects older sessions, and the cookie expires at the same time. A daily Solid Queue recurring job deletes expired session rows.
- A session cookie that matches no active session (tampered, logged out elsewhere or expired) is deleted by the response of any endpoint that looks up the session.
- **Recorded agreement:** `users.legal_accepted_at` is set to the current time once, when the account is created, so it records when the person agreed to the terms of use and the privacy policy; the hosted pages' effective dates show which text was in force then. The app keeps no document version.
  - Set by: sign-up with email and password, and a first Google login that creates the account, from either page.
  - Never changed by: a password login, a returning Google login, linking Google to an existing password account (it keeps the value from its own sign-up), a refused Google login (`google_account_exists`), a password reset or a password change. Deleting the account deletes the row.
  - The client can't set it: the sign-up and Google login bodies accept only their credentials.
  - It is recorded even when `NEXT_PUBLIC_LEGAL_BASE_URL` is unset and the notices are hidden, so every environment that takes sign-ups needs that variable.
  - Accounts created before this column existed have no value, and nothing fills it in later.
- Rate limit: 10 requests per 3 minutes per IP, counted separately for login and sign-up. IPv6 addresses count per /64 network, since one connection usually gets a whole /64. Login is also limited to 10 attempts per hour per account (the normalized email address, from any IP), against credential stuffing spread across many IPs. Over either limit → 429.
- **Known devices:** every login and sign-up sets a `device_id` cookie (`__Host-device_id` in staging and production, encrypted, `HttpOnly`, one year) holding the user ID and a random device ID. A device whose cookie names the account gets its own per-account counter for login and reset emails, so someone hammering an account from elsewhere can't lock its owner out on a device they've used before. Logging out keeps the cookie.
- Email addresses aren't verified at sign-up. Proving ownership of the address happens only through a password reset link or a Google login.

### Emails (Mailjet)
- Transactional mail only, sent through Mailjet's SMTP relay on its free plan (6,000 emails a month, at most 200 a day), from `MAIL_FROM` on `cellow.space`. No newsletters or marketing mail, so no unsubscribe flow.
- Every email is sent by a background job, never inside the request, so a slow or failing Mailjet never fails sign-up or a reset request.
- Mailjet's open and click tracking stay off: click tracking would rewrite the reset link through Mailjet's servers.
- **Welcome email:** sent once when an account is created, by sign-up or by a first Google login. It greets the user and links to the links page (`/links`).

**Accept:** a sign-up enqueues exactly one welcome email to the new address, a failed sign-up enqueues none (mailer and request specs), and on staging the email reaches a real inbox with SPF and DKIM passing.

### Password reset
- "Forgot password?" on the login page → enter an email → `POST /api/password_reset`. The response is the same 202 whether or not an account exists, so the endpoint doesn't reveal which addresses have accounts.
- If the account exists, it gets an email with a link to `${APP_ORIGIN}/reset-password#token=<token>`. The token rides in the URL fragment, which browsers never send to a server, so it stays out of Vercel's and Rails' request logs and `Referer` headers.
- The token is Rails' `has_secure_password` reset token: signed, valid for 15 minutes, and tied to the current password, so it stops working once the password changes (one use only). Nothing is stored for it.
- The reset page sets a new password (same rules as sign-up) with `PATCH /api/password_reset`. Success ends every session of that user, including the one on the device making the request, and sends the user to the login page.
- A Google-only account (no password yet) can use the same flow to set a password.
- Success also sends the "your password was changed" email ([change password](#change-password)).
- Rate limit: 10 requests per 3 minutes per IP for each of the two endpoints, plus 3 reset emails per hour per account (the normalized email address, counted per device on a [known device](#auth)), so nobody can flood an inbox or use up the daily Mailjet quota. Over either limit → 429.

**Accept:** an unknown and a known email get the same 202; the emailed token sets a new password; afterwards the old password, the used token and every earlier session are rejected; an expired or tampered token gets 422 `invalid_token`.

### Google login
- A "Continue with Google" button on the login and sign-up pages, using Google Identity Services. The browser gets a signed Google ID token and posts it to `POST /api/auth/google`. Rails verifies it and starts a normal session with the same cookie as a password login. There's no OAuth redirect through Rails, and Next.js still has no auth library.
- Rails accepts the token only if its signature checks out against Google's published keys, `aud` is this environment's `GOOGLE_CLIENT_ID`, `iss` is Google, it hasn't expired, and `email_verified` is true.
- Matching, in order: the Google account ID (`sub`, stored as `users.google_uid`) → log in. Otherwise an existing user with the same email (ignoring case) → link the Google account to it and log in, but only when Google owns the address: a `gmail.com` / `googlemail.com` address, or a Google Workspace account whose `hd` claim equals the email's domain. For any other address Google only checked the inbox once, when the Google account was made, so a recycled address or a lapsed domain could take over the account; those get 409 `google_account_exists` ("An account with this email address already exists. Log in with your password, or use Forgot password.") and nothing changes. Otherwise → create a user with that email and no password, send the welcome email, and log in.
- **Linking an account that has a password** removes the password and ends that user's existing sessions. The app never verified that email, so whoever set that password may not own the address; Google has now proven who does. The owner can set a password again through [password reset](#password-reset). The login response says when this happened (`password_removed: true`), and the web app tells the user: "Your account is now linked to Google, and your old password was removed. To log in with a password again, use Forgot password."
- The app's email stays as it was if the user's Google address changes later; the match is by `sub`.
- Requested scopes: `openid email profile` only, so the Google consent screen needs no verification. Google login is off (endpoint 404, button hidden) when `GOOGLE_CLIENT_ID` is unset, as in development by default and in CI.
- The OAuth clients list exact JavaScript origins (Google allows no wildcards): `http://localhost:3001` and `https://console-staging.cellow.space` on one client, `https://console.cellow.space` on the other. PR previews get a new domain on every deploy, so they show no Google button; password login works there.
- Rate limit: 10 requests per 3 minutes per IP, like login.

**Accept:** a new Google user is created and gets one welcome email; a returning one is logged in by `sub`; a matching password account is linked, loses its password and its other sessions, and the response has `password_removed: true` (false in every other case); a token with the wrong `aud`, a bad signature, an expired `exp` or `email_verified: false` gets 401 `invalid_google_credential` (request specs with a stubbed verifier, no calls to Google).

### Change password
- The Account page (`/account`, from the user menu) has a "Change password" form: the current password and a new one (same rules as sign-up) → `PATCH /api/me/password`.
- The current password is required, so a stolen session cookie can't take over the account. A wrong one gets 422 `confirmation_failed`.
- The new password must differ from the current one (422 `validation_failed` on `password`).
- Success ends every session of the user, including the one making the change, and starts a new session for this device with a new cookie, so the user stays logged in here and a copy of the old cookie stops working. It also stops any reset link that was already sent, since reset tokens are tied to the password.
- A "your password was changed" email goes to the account's address, with a pointer to [password reset](#password-reset) if it wasn't them.
- A Google-only account has no current password, so the form is replaced by a link to the forgot-password flow, which sets a first password after proving the inbox.
- Rate limit: 10 attempts an hour per user, so the endpoint can't be used to guess the password. Account deletion has its own counter of the same size, so a stolen session gets at most 20 guesses an hour across both.

**Accept:** with the right current password the new one works, the old one doesn't, every earlier session (the old cookie on this device included) is rejected while the new cookie works, and one "password changed" email is enqueued; a wrong current password gets 422 `confirmation_failed` and changes nothing.

### Delete account
- The Account page also shows the email and a "Delete account" button. Deleting is permanent: there's no grace period and no undo.
- The user confirms again before anything is deleted: with their current password, or, for a Google-only account (no password), by signing in with Google again (an ID token whose `sub` is the account's `google_uid`). A stolen session cookie alone can't delete an account.
- What happens, in one transaction:
  - every link of the user is soft-deleted and detached: `deleted_at` is set, `user_id` and the destination become empty. The codes stay taken, so nobody can take over an alias that's already been shared, and they answer with the 404 page.
  - every session of the user is deleted, then the user row (email, password digest, Google ID).
- Data kept elsewhere: PostHog click events stay (they carry link IDs and daily visitor hashes, nothing tied to the user), nightly database backups age out after 14 days, and Mailjet keeps its own sent-mail logs. No goodbye email is sent, since the address is gone.
- Rate limit: 10 attempts an hour per user, counted separately from [change password](#change-password).

**Accept:** with the right password (or Google token) the user, their sessions and their links' destinations are gone, the cookie is cleared, their codes return 404 and can't be reused as aliases, and logging in again fails; a wrong password gets 422 `confirmation_failed` and deletes nothing.

## Link management (owner only)
- Home (`/`) for a logged-in user: totals (links, total clicks, active links) and the shorten form. Logged-out visitors get the anonymous landing page.
- Links page (`/links`): paginated list (25/page) with short URL, destination, total clicks, created date and time, status, and a copy button.
- Edit the destination URL (Safe Browsing check runs again), disable/enable, turn analytics on/off, soft delete.
- QR code: `GET /api/links/:code/qr.svg`, generated with `rqrcode` and shown in the UI with a download option.
- Anonymous links cannot be edited.

**Accept:** a user who is not the owner gets 404 on every owner endpoint, so other users' codes are not revealed.

## Analytics
**Capture:** `ClickJob` sends one PostHog event:

| Field | Value |
|---|---|
| event | `link_clicked` |
| distinct_id | `sha256(ip + user_agent + daily_salt)`, which gives approximate unique visitors and no raw IP stored |
| timestamp | time of the click (not time of job run) |
| properties | `link_id`, `link_code`, `environment` (`APP_ENV`), `$referrer`, `$referring_domain`, `$browser`, `$os`, `$device_type` (parsed in Rails with the `browser` gem), `$ip` (for GeoIP only), `$process_person_profile: false` (no PostHog person profiles; unique visitors come from `distinct_id`). `$referrer` and `$referring_domain` are `$direct` when there is no usable referrer |

Each environment has its own PostHog project (staging and production). In both, enable GeoIP and "discard client IP data". Check that GeoIP country is still populated when the IP is discarded.

**Query:** `GET /api/links/:code/stats?range=7d|30d|90d` → Rails runs HogQL queries saved as PostHog Endpoints (project secret API key, server-side only). The result is cached in Solid Cache for 60 s per `(link, range)`.

```json
{
  "range": "30d",
  "total_clicks": 1234,
  "unique_visitors": 980,
  "timeseries": [{"date": "2026-11-01", "clicks": 40}],
  "referrers": [{"domain": "twitter.com", "clicks": 300}],
  "countries": [{"code": "US", "clicks": 500}],
  "devices": [{"type": "Mobile", "clicks": 700}],
  "browsers": [{"name": "Chrome", "clicks": 600}]
}
```

- The total in the links list comes from `clicks_count`, not PostHog, because it updates almost instantly (via `ClickJob`) and needs no API call.
- If PostHog is unavailable, the stats endpoint returns 503 and the UI shows a retry state. Redirects are unaffected.
- `Analytics` adapter interface (`capture`, `link_stats`) with `PosthogAdapter` and `FakeAdapter`, so tests and offline dev don't need PostHog. With `ANALYTICS_ADAPTER=fake`, `FakeAdapter` returns deterministic generated stats, so the links and stats look populated without PostHog.

**UI:** a per-link page with a range picker, a clicks-over-time line chart, top referrers, countries, devices and browsers.

## Malicious-URL check (Google Safe Browsing v4)
- On create and on destination edit: `threatMatches:find` for `MALWARE`, `SOCIAL_ENGINEERING`, `UNWANTED_SOFTWARE`, `POTENTIALLY_HARMFUL_APPLICATION`.
- Match → 422 `"This URL is flagged as unsafe"`.
- API error or timeout (2 s) → **fail open**: the link is saved with `scan_status = pending`, and `ScanLinkJob` retries with backoff.
- `RescanLinksJob` runs nightly (Solid Queue `config/recurring.yml`) on links not scanned in the last 7 days. A match sets `flagged_at`, and the redirect then shows the interstitial ([redirect](#redirect)). A later scan with no match clears the flag.
- The interstitial follows Google's usage terms: it hedges ("may be unsafe", "possibly harmful"), says the report comes from Google Safe Browsing, and links "Advisory provided by Google" to Google's advisory page. "Continue anyway" links straight to the destination with `rel="noopener noreferrer nofollow"`, and is not counted as a click.
- The Safe Browsing Lookup API is free and for non-commercial use, which fits this portfolio project; a commercial service would move to Google Web Risk.
- Google marks v4 as deprecated. Its docs give no shutdown date, though a user report from March 2026 cites 31 March 2027. We stay on v4 for now. v5's `urls:search` is still alpha and allows 50 URLs a call. The stable `hashes:search` keeps URLs private, but it means implementing URL canonicalization and hash matching ourselves, so moving to it is a later step.

**Accept:** request specs cover clean, flagged and API-timeout cases using WebMock stubs (no real API calls in tests).

## No public stats
- Click stats are only visible to the link's owner, on the link detail page. There is no public stats page, no `/:code+` route and no unauthenticated stats endpoint, so `/:code+` is just an unknown path (404).
- Anonymous links have no stats at all, because their clicks are never tracked ([shorten](#shorten-a-url)). An account's link only gains stats while its analytics switch is on.
