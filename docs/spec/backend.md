# Backend architecture

[← Spec overview](../../SPEC.md)

## Principles
- **Domain rules live in models** (validations, scopes, normalization). **POROs in `app/services`** only coordinate multi-step operations or wrap external services. No dry-rb, interactor or similar gems.
- **The request path never waits on a third party** except the Safe Browsing check when a link is created or edited (2 s timeout, fails open) and the occasional refresh of Google's signing keys on a Google login. Email always goes through a job.
- **Thin controllers:** authenticate → call a model or service → serialize, with errors handled centrally.

## App setup
- `rails new api --api --database=postgresql`, plus:
  - **Cookie middleware** (`ActionDispatch::Cookies`) and `ActionController::Cookies` in `Api::BaseController`, needed by the Rails 8 auth generator's signed `session_id` cookie.
  - **HTML pages:** `RedirectsController` includes `ActionView::Rendering` to render the branded 404 and the unsafe-link warning page (ERB + a small inline stylesheet).
- Auth generator output kept: `User`, `Session`, `Current`, the `Authentication` concern (adapted to return 401 JSON instead of redirecting), and password reset (`PasswordsMailer`, `has_secure_password` reset tokens), with the controller rewritten as the JSON `Api::PasswordResetsController`.

## Directory layout (`/api/app`)
```
controllers/
  api/base_controller.rb          Authentication, Origin check, rescue_from → error shape, pagy
  api/links_controller.rb         index, show, create, update, destroy, qr
  api/stats_controller.rb         GET /api/links/:code/stats
  api/sessions_controller.rb, api/registrations_controller.rb, api/me_controller.rb   (me: show, destroy)
  api/password_resets_controller.rb   POST (request the email), PATCH (set the new password)
  api/google_sessions_controller.rb   POST /api/auth/google
  api/passwords_controller.rb         PATCH /api/me/password
  api/not_found_controller.rb         any other /api path: 404 `not_found` JSON, no auth or Origin check
  concerns/authentication.rb      session cookie, 401 JSON, allow_unauthenticated_access
  concerns/credential_params.rb   email and password params, 400 if they aren't text
  concerns/client_ip.rb           the visitor's IP: forwarded by the web proxy, or the connecting IP
  redirects_controller.rb         GET /:code   (no session, no auth)
models/
  link.rb                         validations (incl. the tracked-links limit), scopes (live, active, anonymous, tracked, expired,
                                  needs_rescan, reserved_destination), expires_at / expired? for anonymous links, code and URL normalization
  url_normalizer.rb               percent-encodes non-ASCII characters after the host
  short_code.rb                   7-char base62 (SecureRandom), never a reserved word
  user.rb, session.rb, current.rb   User: password required unless google_uid is set; reset token (15 min);
                                  close_account! (lock, detach and soft-delete links, delete sessions and the user);
                                  unlimited_tracking? / tracked_links_limit (UNLIMITED_TRACKING_EMAILS)
  reserved_domain.rb              reserved test domains (example.com/.net/.org, .example, .test, .invalid,
                                  .localhost): an email regexp, and Postgres patterns for emails and URLs
services/
  application_service.rb          base class: .call(*args, **kwargs), success / failure Result helpers
  result.rb                       Result = Data.define(:value, :error) { success? }
  links/create.rb                 validate → safety check → SaveWithShortCode (or save, for an alias), under
                                  user.with_lock when analytics is on → :tracking_limit_reached
  links/find_for_redirect.rb      the redirect lookup: a live, enabled, unexpired link by code, or :not_found
  links/update.rb                 assign; a new destination: reset the scan → safety check; save (under
                                  user.with_lock when turning analytics on) → :tracking_limit_reached
  links/save_with_short_code.rb   insert with a generated code, retry on unique violation (max 5)
  users/register.rb               save the user with legal_accepted_at, duplicate-email race → :invalid,
                                  enqueue the welcome email
  users/reset_password.rb         token → user, set the password, delete all sessions, enqueue the
                                  "password changed" email → :invalid_token | :invalid
  users/change_password.rb        authenticate the current password → set the new one (not the same),
                                  delete every session (the controller starts a new one), enqueue the
                                  "password changed" email
                                  → :confirmation_failed | :invalid
  users/destroy.rb                confirm (password or Google sub) → User#close_account! (links: update_all
                                  deleted_at, user_id nil, destination "") → :confirmation_failed | :unavailable
  users/google_sign_in.rb         verify → find by google_uid / link by email when Google owns the address
                                  (else :account_exists) / create (+ welcome email, sets legal_accepted_at)
                                  → value: the user and whether linking removed a password
  google/id_token_verifier.rb     googleauth's verify_oidc with aud = GOOGLE_CLIENT_ID, email_verified check
                                  → :invalid_credential | :unavailable
  url_safety/safe_browsing_client.rb   Faraday, threatMatches:find, batch up to 500 URLs → UrlSafety::Unavailable
  url_safety/check_link.rb        scan an unsaved link's valid destination: a match → :unsafe_url; a failed
                                  lookup or no SAFE_BROWSING_API_KEY → success, left pending (ScanLinkJob)
  analytics/adapter.rb            interface: capture(event:, distinct_id:, timestamp:, properties:),
                                  link_stats(link, range)
  analytics/posthog_adapter.rb    posthog-ruby (sync mode, no in-place retries) for capture → raises
                                  Analytics::CaptureFailed; Faraday to run PostHog Endpoints
  analytics/fake_adapter.rb       deterministic stats generated from a seed (link id)
  analytics/stats_query.rb        HogQL builder + response mapper → Analytics::LinkStats (Data)
  visitor.rb                      daily-salted visitor hash, bot detection, UA parsing (browser gem)
serializers/                      Alba: LinkResource, StatsResource, UserResource
mailers/
  application_mailer.rb           from MAIL_FROM, Mailjet tracking headers off, skip reserved domains
  user_mailer.rb                  welcome
  passwords_mailer.rb             reset (link to APP_ORIGIN/reset-password#token=…), changed
jobs/
  click_job.rb, scan_link_job.rb, rescan_links_job.rb, purge_expired_links_job.rb, purge_test_data_job.rb
views/pages/                      not_found.html.erb, interstitial.html.erb
views/user_mailer/, views/passwords_mailer/, views/layouts/mailer.*   HTML + text part for each email
```
Env vars are read once at boot into `Rails.application.config.x.*` (for example `config.x.short_host`). `config/application.rb` (or an initializer) sets them with `ENV.fetch("VAR", default)` for dev/test, and `config/environments/production.rb` re-reads required ones with `ENV.fetch("VAR")` and no default, so a missing value fails the boot and Kamal's health check stops the deploy. Code under `app/` reads `Rails.configuration.x.<name>`, never `ENV`; only `config/` (including gem initializers such as Sentry) reads `ENV`.

## Services and Result
```ruby
result = Links::Create.call(url:, user: Current.user, custom_alias:, analytics_enabled:)   # user is nil for anonymous links
if result.success?
  render json: LinkResource.new(result.value).serialize, status: :created
else
  render_failure(result)   # :invalid | :alias_taken | :unsafe_url (all 422 with fields)
end
```
- Services inherit from `ApplicationService`, which defines the single `.call` method. Each declares its arguments in `initialize` and implements `#call`, returning a `Result` through the private `success` / `failure` helpers. Unexpected failures (bugs, the database being down) still raise, and `rescue_from` handles them.
- The tracked-links limit is a `Link` validation (`analytics_enabled`, `:limit_reached`). `Links::Create` and `Links::Update` save under `user.with_lock` when turning analytics on, so two concurrent requests can't both pass the count; the services return `:tracking_limit_reached`.
- No service for simple reads or toggles. `Current.user.links.live.find_by!(code:)` and `link.update!(disabled_at: …)` stay in the controller. The one exception is the redirect lookup, `Links::FindForRedirect`.

## Request handling

| Concern | Implementation |
|---|---|
| **Authorization** | Owner scoping only: `Current.user.links.live.find_by!(code:)`. A miss → `RecordNotFound` → 404 (other users' links stay hidden). No Pundit. `links#create` uses `allow_optional_authentication`: it resumes the session when there is one, and a missing, invalid or expired cookie makes the request anonymous instead of a 401. |
| **Serialization** | Alba resources, kept in line with the rswag schemas. Request specs validate responses against the schema. |
| **Pagination** | pagy (25/page) → `{ data: [...], meta: { page, pages, count } }` |
| **Errors** | `rescue_from` in `Api::BaseController`: `RecordNotFound` → 404, `RecordInvalid` / `Result` `:invalid`, `:alias_taken` and `:unsafe_url` → 422 with `fields`, `ActionController::ParameterMissing`, malformed JSON or undecodable params (`ActionController::BadRequest`) → 400, rate limit → 429, `Analytics::Unavailable` → 503, `StandardError` → 500 (generic message, reported to Sentry). |
| **Rate limiting** | Rails 8 `rate_limit` on `links#create`, `sessions#create`, `registrations#create`, `password_resets#create`, `password_resets#update`, `google_sessions#create`, `passwords#update` and `me#destroy`, stored in Solid Cache (shared across processes). `links#create` has two separate counters: logged-in requests are keyed by an HMAC of the user ID (named `user`), anonymous ones by the client IP HMAC below, and neither counts toward the other. `sessions#create` also has a second limit (10 an hour) keyed by an HMAC of the normalized email address, skipped when the request has no usable email. `password_resets#create` has the same kind of per-email limit at 3 an hour. On a known device (its encrypted `device_id` cookie names the account with that email) both per-email keys also include the device ID, so the device gets its own counter. `passwords#update` and `me#destroy` are keyed by the user ID HMAC instead of the IP (10 an hour each). Rails keys `rate_limit` counters by controller, so the two don't share a counter. Everything else is keyed by an HMAC of the client IP: `X-Client-Ip` if `API_PROXY_TOKEN` is set, `X-Proxy-Token` matches it and the value is a single IP address, otherwise `request.remote_ip`; an IPv6 address is reduced to its /64 network first |
| **CSRF** | A `before_action` in `Api::BaseController` checks `Origin` against `ALLOWED_ORIGINS` for POST/PATCH/PUT/DELETE → 403, also when the header is missing |
| **Params** | `params.expect(link: [:url, :alias])` (Rails 8) |
| **External HTTP** | Faraday with explicit timeouts: Safe Browsing open 1 s / read 2 s, PostHog query open 2 s / read 5 s. PostHog capture keeps posthog-ruby's timeouts (open 4 s / read 8 s) and only runs in `ClickJob`. No retries during a request; retries happen only in jobs. Google's ID-token signing keys are fetched and cached by `googleauth` (they rotate rarely), so most Google logins make no outbound call. Mail is never sent during a request. |

## Routes
```ruby
namespace :api do
  resource  :session, only: %i[create destroy]
  resource  :registration, path: "registrations", only: :create
  resource  :me, controller: "me", only: %i[show destroy] do
    resource :password, only: :update
  end
  resource  :password_reset, only: %i[create update]
  post "auth/google", to: "google_sessions#create"
  resources :links, param: :code, only: %i[index show create update destroy] do
    get :stats, on: :member, to: "stats#show"
    get :qr,    on: :member, defaults: { format: :svg }
  end
end
get "up", to: "health#show"                 # {status, version, sha}; 503 if the database is down
get "api/health", to: "health#show"         # the same, reachable through the Next.js /api rewrite
mount MissionControl::Jobs::Engine, at: "/jobs"
mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?
mount Rswag::Ui::Engine, at: "/api/docs" if Rails.configuration.x.api_docs_enabled  # dev + staging
match "api(/*path)", to: "api/not_found#show", via: :all, format: false   # after every /api route and mount: JSON 404

# Last: short codes
constraints(code: /[A-Za-z0-9_-]{3,30}/) do
  get "/:code", to: "redirects#show", format: false
end
```
The reserved-words list ([reserved words](product.md#shorten-a-url)) includes every top-level path above (`api`, `up`, `jobs`, …) so an alias can never shadow a route.

## Redirect hot path (`RedirectsController#show`)
1. `Links::FindForRedirect.call(code)` runs `Link.live.select(:id, :user_id, :analytics_enabled, :created_at, :code, :destination_url, :disabled_at, :flagged_at).find_by(code:)`: one indexed lookup, under 1 ms on the same machine.
2. Missing, deleted, disabled or expired (an anonymous link 7 days old, `Link#expired?`, checked in memory) → `Result.failure(:not_found)` → render `pages/not_found` (404). Flagged → render `pages/interstitial` (200).
3. `Visitor.new(ip: client_ip, user_agent:)`: bot check. Bots are redirected without being counted. Anonymous links and links with analytics off (`Link#tracks_clicks?`, which needs both an owner and `analytics_enabled`) skip this step and the next: they are never tracked.
4. `ClickJob.perform_later(link_id:, link_code:, occurred_at: Time.current, ip:, user_agent:, referrer:)`: one `INSERT` into Solid Queue. The user agent and referrer are forced to valid UTF-8 and capped at 1 KB first.
5. `redirect_to result.value.destination_url, status: :found, allow_other_host: true` + `Cache-Control: no-store`.

No session lookup, no cookies, no cache in front of the lookup (Solid Cache is also Postgres, so it would only add a query). The controller inherits from `ActionController::API` and skips the `Authentication` concern.

## Jobs (Solid Queue, inside Puma)

| Job | Queue | Behavior |
|---|---|---|
| `ClickJob` | `analytics` | `Link.update_counters(link_id, clicks_count: 1)` on the first execution only (a retry never counts a click twice), then `Analytics.adapter.capture(...)` with `timestamp: occurred_at`. `retry_on Analytics::CaptureFailed` (PostHog unreachable or not accepting the event) ×5 with growing delays, then logged and discarded (a lost analytics event is acceptable; the counter is already incremented). Any other error is logged by class, sent to Sentry and the job discarded, so no failed execution keeps the IP. `self.log_arguments = false`, because its arguments hold the visitor's IP and user agent and Active Job logs arguments at info level. |
| `ScanLinkJob` | `default` | Enqueued when a create or edit saves a link as `pending`. Rescans it if still `pending`. `retry_on UrlSafety::Unavailable` ×8 with growing delays, then left `pending` for the nightly rescan. A match → `flagged`. A destination edited during the lookup keeps its own pending scan. |
| `RescanLinksJob` | `default` | Nightly at 2am (`config/recurring.yml`). `Link.needs_rescan` (live, never scanned or not in 7 days) in batches of 500 → one Safe Browsing call per batch. A match flags the link (keeping the first `flagged_at`); no match marks it `clean` and clears an old flag. `retry_on UrlSafety::Unavailable`; batches already scanned aren't repeated. |
| `PurgeExpiredLinksJob` | `default` | Hourly (`config/recurring.yml`): hard-deletes `Link.expired`, live anonymous links at least 7 days old, in batches. Detached links of closed accounts have `deleted_at` set, so they stay and their codes stay taken. |
| `PurgeTestDataJob` | `default` | Daily at 4am (`config/recurring.yml`), and does nothing unless `APP_ENV` is `staging`. For data created more than a day ago (the staging e2e runs): hard-deletes the links of accounts on reserved domains (`User.reserved_email`) and closes those accounts with `User#close_account!`, and hard-deletes anonymous links to reserved domains (`Link.anonymous.reserved_destination`). |

- Production doesn't keep finished jobs (`preserve_finished_jobs = false`), because `ClickJob` arguments hold the visitor's raw IP and the queue database is in the nightly backup. Solid Queue's recurring cleanup task still runs for rows left from before.
- **Mission Control – Jobs** at `/jobs`, behind HTTP basic auth (`MISSION_CONTROL_USER` / `_PASSWORD`), for inspecting queues, failed jobs and retries.

## Mail (Action Mailer + Mailjet)
- **Delivery:** Action Mailer's built-in `:smtp` method, no Mailjet gem: `in-v3.mailjet.com`, port 587 with STARTTLS required, user name `MAILJET_API_KEY`, password `MAILJET_SECRET_KEY`. EC2 only blocks outbound port 25, and the security group allows all egress.
- **Environments:** `:smtp` in production (staging and prod, each with its own Mailjet keys), `:letter_opener_web` in development (open `/letter_opener` to read sent mail), `:test` in test. Mailer previews live in `spec/mailers/previews`.
- **Always `deliver_later`**, on the `mailers` queue. Jobs are enqueued after the transaction commits, so a rolled-back sign-up sends nothing. `ApplicationMailer` uses a delivery job that retries SMTP and network errors 5 times with growing delays, then gives up (the user can ask again).
- `ApplicationMailer` drops mail whose recipients are all on reserved domains (`ReservedDomain`), so test sign-ups such as the staging e2e run don't bounce in Mailjet.
- Job arguments are the user (a GlobalID) only. The reset token is generated in the mailer when the job runs, so it's never stored in Solid Queue or logged.
- `ApplicationMailer` sets `X-Mailjet-TrackOpen: 0` and `X-Mailjet-TrackClick: 0` on every message (tracking is also off in the Mailjet account), and links use `APP_ORIGIN`.
- Request parameter logs filter `passw`, `email`, `token`, `credential` (the Google ID token, which carries the user's email and would log anyone in until it expires) and the rest of `filter_parameter_logging.rb`.
- Mail content isn't logged in production (Action Mailer logs bodies only at debug level). SMTP errors can quote the recipient's address, so the Sentry `before_send` drops the message of `Net::SMTP*` errors and keeps only the class.

## Analytics stats query
- `Analytics::StatsQuery` holds **5 HogQL queries**, saved in each PostHog project as Endpoints named `link_stats_<name>`. The adapter runs them in parallel (threads, each with its own Faraday connection) with `POST /api/environments/:id/endpoints/:name/run`, authenticated by a project secret API key with only the `endpoint:read` scope:
  1. totals + unique visitors (`count()`, `count(DISTINCT distinct_id)`)
  2. daily timeseries (`toStartOfDay(timestamp)`, in the project's timezone, which must stay UTC)
  3. top 10 referring domains
  4. top 10 countries (`properties.$geoip_country_code`)
  5. devices and browsers (`$device_type`, `$browser`)
- Filters: `event = 'link_clicked' AND toString(properties.link_id) = {variables.link_id} AND properties.environment = {variables.environment} AND timestamp >= toDateTime({variables.since}, 'UTC')`. Rails sends the three as Endpoint `variables` (all strings; `since` is the first UTC day of the range, so the range is whole UTC days ending today), never pasted into the query.
- **Setup, per PostHog project:** define the String variables `link_id`, `environment` and `since` under data management, then save each query that `bin/rails analytics:endpoints` prints as an Endpoint with the printed name (SQL editor → Save as endpoint). The repo is the source of truth: when a query changes, update the Endpoints in both projects with the same deploy. A missing or renamed Endpoint gets 404 from PostHog, so the stats endpoint answers 503 and Sentry shows the error.
- The response is mapped to the [analytics](product.md#analytics) shape and cached for 60 s by `Analytics.link_stats(link, range:)`, which wraps the adapter in `Rails.cache.fetch(["stats", link.id, range], expires_in: 60.seconds)`; the controllers call that, never the adapter.
- Any failure or timeout (an error status, a body that isn't JSON or has no `results`) raises `Analytics::Unavailable` → 503 `analytics_unavailable`, logged and sent to Sentry by class and message only.

## Visitor (client identity, no raw IP stored)
- IP: `client_ip` (`ClientIp` concern): the IP the web proxy forwards with `API_PROXY_TOKEN`, else `request.remote_ip`, with kamal-proxy configured as a trusted proxy so `X-Forwarded-For` is honored.
- `visitor_id = SHA256(ip + user_agent + daily_salt)`. The daily salt is derived from `secret_key_base` + the UTC date of the click, so the same visitor can't be linked across days.
- Bot detection: the `browser` gem's `bot?`, which already covers Slackbot, Twitterbot, facebookexternalhit, Discordbot, LinkedInBot, WhatsApp, curl, wget and an empty user agent, in every environment.
- UA parsing (`browser` gem) → `$browser`, `$os`, `$device_type` sent as PostHog properties.

## Observability
- **Logs:** JSON to stdout, one line per request (`request_id`, method, path, status, duration_ms, `link_code` when present, `user_id` when signed in). IPs aren't logged. Read them with `kamal app logs -d production`. **Not built yet:** for now Rails writes its default text lines tagged with the request id (`config/environments/production.rb`); the JSON request log comes with the link endpoints (step 3), when `link_code` exists. Until then `RequestLogger` (`config/initializers/request_logging.rb`) replaces `Rails::Rack::Logger` in every environment so the `Started …` line has no `for <ip>`, and `ip_spoofing_check` is off so a client sending conflicting `Client-Ip` and `X-Forwarded-For` headers doesn't raise an error whose message (logged and sent to Sentry) holds both IPs; `X-Forwarded-For` still wins over `Client-Ip` in `request.remote_ip`. Thruster's request log is off (`THRUSTER_LOG_REQUESTS=false`). kamal-proxy's request log can't be turned off on its own and records the client IP, so its container runs with Docker's `none` log driver and keeps no logs at all ([Kamal](infrastructure.md#kamal)).
- **Sentry** (free Developer plan; `sentry-ruby` + `sentry-rails`, `config/initializers/sentry.rb`), one project per app:
  - `release: APP_VERSION` (the same name in staging and production, since one image runs in both), `environment: APP_ENV`, and a `git_sha` tag. Between releases `version.txt` holds the last released version, so staging events carry that version; the `git_sha` tag tells builds apart.
  - Off when `SENTRY_DSN` is unset (dev, test, or a deploy whose environment lacks it), so a deploy never depends on Sentry.
  - Errors are captured from requests and jobs. Events are sent from a background thread, so no request waits on Sentry. Performance tracing is off (it uses up free-plan quota).
  - **No personal data** (`data_collection`, which replaces the deprecated `send_default_pii`): no user or IP, no cookies, bodies, query strings or job arguments (`ClickJob` carries the visitor's IP and user agent). Request headers and the Rack env are allow-listed (`Content-*`, `Accept*`, `Host`, `Origin`, `X-Request-Id`, `SERVER_*`); everything else, including `REMOTE_ADDR`, `X-Forwarded-For`, `User-Agent` and `Referer`, is sent as `[Filtered]`. Both Sentry projects also have *Prevent Storing of IP Addresses* turned on.
  - The Next.js side uses `@sentry/nextjs` with the same release name, environment and tag, so errors from both sides match up with release-please versions ([frontend](frontend.md#errors-loading-and-empty-states)).
- **Uptime:** UptimeRobot (free plan, 5-minute checks, email alerts) runs an HTTP(s) monitor on `https://go.cellow.space/up`, which returns 503 when the database is unreachable. Staging isn't monitored: it's stopped most of the time on purpose, so it would alert on every stop.

## Gems
`rails ~> 8.1`, `pg`, `puma`, `solid_queue`, `solid_cache`, `mission_control-jobs`, `bcrypt`, `alba`, `pagy`, `faraday`, `posthog-ruby`, `googleauth`, `browser`, `rqrcode`, `sentry-ruby`, `sentry-rails`, `bootsnap`, `kamal`, `thruster` (optional; kamal-proxy already terminates TLS).
Dev/test: `letter_opener_web` (dev only), `rspec-rails`, `rswag`, `factory_bot_rails`, `shoulda-matchers`, `webmock`, `rubocop-rails-omakase`, `brakeman`, `bundler-audit`.
