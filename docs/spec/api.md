# API and data model

[← Spec overview](../../SPEC.md)

## Data model

```
users
  id, email (unique, citext)
  password_digest  nullable              # null = Google-only account
  google_uid       string, nullable, unique index   # Google `sub`
  legal_accepted_at  datetime, nullable  # last agreement to the terms and privacy policy
  timestamps

sessions                      # Rails 8 auth generator, plus a hashed token
  id, user_id, user_agent, token_digest (unique), timestamps

links
  id               bigint pk
  user_id          fk, nullable          # null = anonymous
  code             string, unique index  # case-sensitive
  destination_url  text, not null
  custom_alias     boolean, default false
  clicks_count     integer, default 0
  analytics_enabled boolean, default false  # clicks tracked only when true (and the link has an owner)
  stats_public     boolean, default true   # unused: ignored by the app (ignored_columns), dropped in build step 9
  disabled_at      datetime
  deleted_at       datetime              # soft delete; code stays reserved
  scan_status      enum: pending|clean|flagged
  flagged_at       datetime
  flag_reason      string
  last_scanned_at  datetime
  timestamps
  index (user_id, created_at desc)
```

## API endpoints

| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `/api/registrations` | – | Sign up |
| POST | `/api/session` | – | Log in |
| DELETE | `/api/session` | user | Log out |
| GET | `/api/me` | user | Current user |
| PATCH | `/api/me/password` | user | Change the password |
| DELETE | `/api/me` | user | Delete the account |
| POST | `/api/password_reset` | – | Email a password reset link |
| PATCH | `/api/password_reset` | – | Set a new password with the emailed token |
| POST | `/api/auth/google` | – | Log in or sign up with a Google ID token |
| POST | `/api/links` | optional | Shorten |
| GET | `/api/links` | user | List own links |
| GET | `/api/links/:code` | owner | Link detail |
| PATCH | `/api/links/:code` | owner | Edit destination / disable |
| DELETE | `/api/links/:code` | owner | Soft delete |
| GET | `/api/links/:code/stats` | owner | Analytics |
| GET | `/api/links/:code/qr.svg` | owner | QR code |
| GET | `/:code` | – | Redirect |
| GET | `/up` | – | Health check |

Errors use the shape `{ "error": { "code": "validation_failed", "message": "...", "fields": { "url": ["..."] } } }`. `fields` is null unless it's a 422. Codes so far: `validation_failed` and `alias_taken` and `unsafe_url` (422; `unsafe_url` means Google Safe Browsing flagged the URL, with the error on `url`, or `destination_url` when editing), `tracking_limit_reached` (422, analytics would be on for more links than `tracked_links_limit`), `bad_request` (400), `unauthenticated` (401, missing or expired session), `invalid_credentials` (401, failed login), `invalid_google_credential` (401, rejected Google ID token), `google_account_exists` (409, a Google login whose email matches an existing account at a domain Google doesn't own), `invalid_token` (422, password reset token invalid or expired; `fields` is null), `confirmation_failed` (422, wrong current password, or wrong password or Google account when deleting the account; `fields` is null), `invalid_origin` (403), `unsupported_media_type` (415, a state-changing request whose body isn't `application/json`), `not_found` (404, also for any `/api` path or method with no route, before auth and the Origin check), `rate_limited` (429), `internal_error` (500), `google_unavailable` (503, Google's signing keys couldn't be fetched), `analytics_unavailable` (503, the PostHog query failed or timed out).

**Auth endpoints:**

| Request | Body | Success | Errors |
|---|---|---|---|
| `POST /api/registrations` | `{ "user": { "email", "password" } }` | 201, user, sets the cookie | 400, 403, 422, 429 |
| `POST /api/session` | `{ "session": { "email", "password" } }` | 201, user, sets the cookie | 400, 401 `invalid_credentials`, 403, 429 |
| `DELETE /api/session` | – | 204, no body, deletes the session and clears the cookie | 401 `unauthenticated`, 403 |
| `GET /api/me` | – | 200, user | 401 `unauthenticated` |
| `PATCH /api/me/password` | `{ "password_change": { "current_password", "password" } }` | 204, no body, deletes every session of the user and sets the cookie for a new one | 400, 401 `unauthenticated`, 403 `invalid_origin`, 422 `confirmation_failed` or `validation_failed` on `password` (including a new password equal to the current one), 429 |
| `DELETE /api/me` | `{ "account": { "password" } }`, or `{ "account": { "google_credential" } }` for an account without a password | 204, no body, deletes the account and clears the cookie | 400, 401 `unauthenticated`, 403 `invalid_origin`, 422 `confirmation_failed`, 429, 503 `google_unavailable` |
| `POST /api/password_reset` | `{ "password_reset": { "email" } }` | 202, no body, the same for unknown emails | 400, 403, 429 |
| `PATCH /api/password_reset` | `{ "password_reset": { "token", "password" } }` | 204, no body, deletes every session of the user | 400, 403, 422 `invalid_token` or `validation_failed` on `password`, 429 |
| `POST /api/auth/google` | `{ "google": { "credential", "legal_accepted" } }` (the ID token from Google Identity Services; `legal_accepted: true` from the sign-up page records the agreement) | 201, user plus `password_removed` (true only when linking removed a password), sets the cookie | 400, 401 `invalid_google_credential`, 403, 404 when Google login is off, 409 `google_account_exists`, 429, 503 `google_unavailable` |

- The user body is `{ "email": "user@example.com", "has_password": true, "tracked_links_limit": 3 }`. `has_password` tells the Account page which confirmation to ask for. `tracked_links_limit` is how many live links may have analytics on at once, `null` for an unlimited account ([shorten](product.md#shorten-a-url)).
- A missing `user` / `session` object, or a credential that isn't text (wrong type, null byte, invalid encoding), gets 400. A missing or empty credential gets 422 on sign-up and 401 on login. An email address that's taken, including by a concurrent sign-up, gets 422 `validation_failed` on `email`.
- The session cookie is `__Host-session_id` in staging and production and `session_id` in development and test, since the prefix requires HTTPS. It holds a random 256-bit token. Only its SHA-256 digest is stored, so neither a database leak nor a leaked `SECRET_KEY_BASE` lets anyone forge a session.
- Login, sign-up, Google login and a password change also set the encrypted `device_id` cookie ([known devices](product.md#auth)). It only changes which per-account rate-limit counter applies; it never authenticates anything.
- Every response from these endpoints, errors included, has `Cache-Control: no-store`, so no browser or proxy cache keeps the user's email address.
- The current password is checked before the new one, so a wrong current password gets `confirmation_failed` whatever the new password is. An account without a password gets `confirmation_failed` too.
- The token is checked before the password, so an invalid token gets `invalid_token` whatever the password. A wrong-type `email`, `token`, `password` or `credential` gets 400, like the other credentials.
- Login (password or Google) always starts a new session, whatever cookie the request carries, and never ends another one.
- An unknown email address and an account without a password both run a bcrypt hash, so response times don't reveal which accounts exist or which are Google-only.
- Every endpoint that looks up the session deletes a non-empty session cookie that matches no active session, with the same attributes as logout, on its 401 or anonymous response. A valid cookie is never sent back, and endpoints that don't authenticate (`/up`, `/api/health`, redirects) never touch the cookie.
- The Origin is checked before the session, so a bad Origin gets 403 even when logged out.

**Link endpoints:**

- The link body is `{ "code", "short_url", "destination_url", "custom_alias", "clicks_count", "analytics_enabled", "status", "created_at", "expires_at" }`, the same from `POST`, `GET` and `PATCH`. `expires_at` is 7 days after `created_at` for an anonymous link and `null` for an account's link. `status` is `active`, `disabled` or `flagged`; `disabled` wins over `flagged`, because a disabled link answers 404 either way.
- `GET /api/links?page=` returns the user's links without the deleted ones, newest first, as `{ "data": [link, ...], "meta": { "page", "pages", "count" }, "summary": { "clicks", "active" } }` with 25 a page. `summary` covers all of the user's live links, not just the page: `clicks` sums `clicks_count`, and `active` counts links that are neither disabled nor flagged. A missing or invalid `page` means 1, and a page past the last one returns an empty `data` with 200.
- `GET /api/links/:code` returns 404 `not_found` for another user's link, an anonymous link, a deleted link and an unknown code alike. Disabled and flagged links are still returned to their owner.
- `POST /api/links` takes `{ "link": { "url", "alias", "analytics_enabled" } }`. `analytics_enabled` defaults to `false`, is ignored for anonymous links (always `false`), and gets 400 if it isn't `true` or `false`. Asking for analytics past the [limit](product.md#shorten-a-url) gets 422 `tracking_limit_reached` with `fields.analytics_enabled`.
- `PATCH /api/links/:code` takes `{ "link": { "destination_url", "disabled", "analytics_enabled" } }`, any of the keys, and returns 200 with the link. `disabled: true` sets `disabled_at` (kept if already set), `false` clears it. `analytics_enabled` turns click tracking on or off; turning it on past the limit gets 422 `tracking_limit_reached`. A new `destination_url` follows the shorten rules, and its 422 errors are keyed `destination_url`; when it changes, the link goes back to `scan_status: pending` and any flag is cleared. A `disabled` or `analytics_enabled` that isn't `true` or `false`, a `destination_url` that isn't text, or a body with none of the keys, gets 400. Nothing is saved when any value is rejected.
- `DELETE /api/links/:code` soft-deletes the link (`deleted_at`) and returns 204. It stops redirecting and leaves the list, its code stays taken, and a second delete gets 404.
- `GET /api/links/:code/qr.svg` returns 200 `image/svg+xml`: a QR code of the link's `short_url`, black on white with a four-module quiet zone, with `width`, `height` and a `viewBox` so it scales. Disabled and flagged links still get theirs. It has `Cache-Control: max-age=3600, private`: the image never changes for a code, and `private` keeps shared caches from storing an owner-only response. Errors stay JSON (401 `unauthenticated`, 404 `not_found`) even though the format is SVG. `/api/links/:code/qr` without the extension answers the same; any other extension (`.png`, `.json`) gets 404 `not_found`.
- `GET /api/links/:code/stats?range=` returns the [analytics](product.md#analytics) shape for the owner, disabled and flagged links included. `range` is `7d`, `30d` or `90d` (default `30d`); anything else gets 400. `timeseries` has one entry per UTC day of the range, oldest first and today last, with zeros for days without clicks. `referrers` are referring domains (`$direct` without a usable referrer); `countries[].code` is null when GeoIP found no country; `referrers`, `countries` and `browsers` are the top 10. A PostHog error or timeout gets 503 `analytics_unavailable`, and a failure is never cached.
- Every owner endpoint answers another user's or an anonymous link with the same 404.

**OpenAPI contract:** the `/api/*` endpoints are described in **rswag** request specs, which generate `api/swagger/v1/openapi.yaml` (committed). The web client's types are generated from that file ([frontend](frontend.md)). Docs are served at `/api/docs` in dev and staging only.

**CSRF:** besides `SameSite=Lax` cookies, Rails rejects state-changing `/api/*` requests (POST/PATCH/PUT/DELETE) whose `Origin` header is missing or isn't in `ALLOWED_ORIGINS`: the web app's origin (the same value as `APP_ORIGIN`), plus the Vercel preview-domain pattern for this project in staging. Rejected requests get 403. A state-changing request with a body must also send `Content-Type: application/json` (415 otherwise, checked after the Origin), so no HTML form or other "simple" cross-site request can reach a parsed body, even from an origin the staging wildcard admits.

## Mobile clients (not built)

Only the web app is built. When a native mobile app is needed, add bearer tokens alongside the cookie as their own build step. Sessions stay as they are: the same `sessions` row, random token, SHA-256 digest, 30-day expiry and instant revocation.

- **Why the cookie isn't enough:** native HTTP clients handle cookies awkwardly, and the norm is a token in `Authorization: Bearer <token>`, kept in the iOS Keychain or Android Keystore. Native apps also send no `Origin`, so today every state-changing request from one, login included, gets 403. The app would call `https://go.cellow.space/api/*` directly, not through the Next.js rewrite.
- **Login:** a mobile login (for example `POST /api/tokens`, or `POST /api/session` with a client flag) returns `{ "token": "...", "expires_at": "...", "user": { ... } }` and sets no cookie. Sign-up gets the same variant. Same credential rules, error codes and rate limits as the web endpoints.
- **Requests:** the `Authentication` concern also reads `Authorization: Bearer <token>` and looks it up with `Session.find_active_by_token`. A request may carry the cookie or the header, not both (400).
- **CSRF:** requests authenticated by the bearer header skip the Origin check, because browsers never send that header on their own. Cookie requests keep the check. The mobile login and sign-up must not set a cookie, or they would reopen login CSRF.
- **Logout:** `DELETE /api/session` with the header deletes the row. The app then deletes its stored token.
- **Rate limits:** unchanged, keyed by IP and by account. Without the Next.js proxy the client IP is the connecting address.
- **Spec work when it's built:** OpenAPI security scheme for the bearer token, request specs for the header path (including that it skips the Origin check and that cookie requests don't), and updates to this section, [backend](backend.md) and [product](product.md).
