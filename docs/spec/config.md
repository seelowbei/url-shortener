# Config and secrets

[← Spec overview](../../SPEC.md)

Values differ per environment ([environments and release flow](delivery.md#environments-and-release-flow)). The API gets them from Kamal destination secrets (`.kamal/secrets.staging`, `.kamal/secrets.production`) that read from GitHub Environment secrets. The web app gets them from Vercel environment variables. The same Docker image runs in staging and production, so nothing environment-specific is baked into the image.

**Every API secret is a per-environment env var.** The app has no Rails encrypted credentials file and no `RAILS_MASTER_KEY`. Both staging and prod run `RAILS_ENV=production`, so a shared credentials file couldn't give them different secrets. To add a secret: set it in each GitHub environment, reference it in `.kamal/secrets.<destination>`, and list it under `env.secret` in `config/deploy.yml`. Staging and production never share a secret value.

**GitHub environments.** The deploy jobs read every secret from their environment, not from repo secrets (only the release-please App lives at repo level):

| Secret | `staging` | `production` |
|---|---|---|
| `SECRET_KEY_BASE`, `POSTGRES_PASSWORD`, `KAMAL_SSH_PRIVATE_KEY` | its own value | its own value |
| `MAILJET_API_KEY`, `MAILJET_SECRET_KEY` | its own key pair | its own key pair |
| `KAMAL_REGISTRY_PASSWORD` | its own GHCR token | its own GHCR token |
| `POSTHOG_PROJECT_API_KEY` | the staging project's key | the production project's key |
| `POSTHOG_SECRET_API_KEY`, `POSTHOG_PROJECT_ID` | a project secret API key of the staging project with only the `endpoint:read` scope, and that project's ID | the same for the production project |
| `SAFE_BROWSING_API_KEY` | same value in both (one Google Cloud key) | same value in both |
| `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET`, `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` | same value in both (CI credentials, not app secrets) | same value in both |
| `VERCEL_AUTOMATION_BYPASS_SECRET` | yes | – (`console.cellow.space` is public) |

`production` has you as required reviewer and only allows deployments from `main`. `staging` has no protection rules. `SENTRY_DSN` (the Rails project's DSN, same value in both; optional) came with step 2.9. `API_PROXY_TOKEN` (optional) came with step 3: a different value per environment, and the same value in Vercel for that environment. `UNLIMITED_TRACKING_EMAILS` (optional) came with step 9. `MAILJET_API_KEY` / `MAILJET_SECRET_KEY` come with step 4.2. `POSTHOG_PROJECT_API_KEY` comes with step 6, `POSTHOG_SECRET_API_KEY` and `POSTHOG_PROJECT_ID` with step 7, `SAFE_BROWSING_API_KEY` with step 8. Keys for later features (Mission Control) are added to both in the build steps that use them.

| Var | Where |
|---|---|
| `DATABASE_URL` (`postgres://…@url-shortener-db:5432/…`, Docker network only) | api |
| `POSTGRES_PASSWORD` | api (Kamal secret, shared by the accessory and the app) |
| `BACKUP_BUCKET` (the prod stack's `bucketName` output, `url-shortener-backups-<account-id>`; no access keys, the instance role signs requests) | backup container (prod only, clear value in `config/deploy.production.yml`) |
| `BACKUP_DATABASES` (space-separated databases to dump), `AWS_REGION` (`ap-southeast-1`), `PGHOST` (`url-shortener-db`), `PGUSER` (`url_shortener`), plus the `POSTGRES_PASSWORD` secret | backup container (prod only, [backups](infrastructure.md#backups)) |
| `SHORT_HOST` (`go.cellow.space`; staging `go-staging.cellow.space`), `APP_ORIGIN` (`https://console.cellow.space`; staging `https://console-staging.cellow.space`; the web app that emails link to) | api |
| `SECRET_KEY_BASE` (different per environment, from `bin/rails secret`; signs cookies and seeds the visitor-hash salt) | api (Kamal secret, GitHub environment secret) |
| `KAMAL_REGISTRY_PASSWORD` (GHCR token, `write:packages`, one per environment) | api (Kamal secret, GitHub environment secret) |
| `POSTHOG_PROJECT_API_KEY` (the write-only project key; a separate PostHog project per environment, so staging never writes into production's analytics), `POSTHOG_HOST` (`https://us.i.posthog.com`, also the default) | api (capture; the key is a Kamal secret and a GitHub environment secret in `staging` and `production`, the host a clear value in `config/deploy.yml`) |
| `POSTHOG_SECRET_API_KEY` (a project secret API key of that environment's project, `endpoint:read` scope only; not tied to a user), `POSTHOG_PROJECT_ID` (that environment's project), `POSTHOG_QUERY_HOST` (`https://us.posthog.com`, also the default: Endpoints run on the app host, not the ingestion host) | api (stats queries, never sent to the browser; the key and ID are Kamal secrets and GitHub environment secrets in `staging` and `production`, required by `ANALYTICS_ADAPTER=posthog`; the host a clear value in `config/deploy.yml`) |
| `SAFE_BROWSING_API_KEY` (a Google Cloud API key with the `safebrowsing.googleapis.com` service ("Safe Browsing API") enabled and as its only API restriction; "Safe Browsing API (Legacy)" is `safebrowsing-json.googleapis.com`, and a key limited to it gets 403 `ACCESS_DENIED`; one key for both environments, [delivery](delivery.md); required in production, and an empty value turns the check off, as in the e2e container; unset in dev and test, where links stay `pending`) | api (Kamal secret, GitHub environment secret in `staging` and `production`) |
| `MAILJET_API_KEY`, `MAILJET_SECRET_KEY` (SMTP user name and password; a separate key pair per environment, from a Mailjet sub-account API key for staging, so staging never holds production's; both environments share the account's 200-a-day free quota; required in production) | api (Kamal secret, GitHub environment secret in `staging` and `production`) |
| `MAIL_FROM` (sender address and name: production `Cellow URL Shortener <no-reply@cellow.space>`, staging `Cellow URL Shortener Staging <no-reply-staging@cellow.space>`; dev default `no-reply@localhost`) | api (clear value in `config/deploy.<destination>.yml`) |
| `GOOGLE_CLIENT_ID` (OAuth web client ID, public by design: one client for development and staging, another for production; optional: Google login is off when it's unset) | api (clear value in `config/deploy.<destination>.yml`; dev reads it from the environment) |
| `NEXT_PUBLIC_GOOGLE_CLIENT_ID` (the same value as the API's `GOOGLE_CLIENT_ID` for that environment; the Google button is hidden when it's unset) | web (Vercel Preview and Production; set locally to try Google login in dev) |
| `ANALYTICS_ADAPTER` (`posthog`/`fake`; defaults to `fake`, so dev and test never call PostHog) | api (`posthog` as a clear value in `config/deploy.yml`) |
| `APP_ENV` (`staging`/`production`; labels, Sentry `environment`, PostHog `environment` property; `PurgeTestDataJob` runs only in `staging`) | api (clear value in `config/deploy.<destination>.yml`) |
| `SENTRY_DSN` (Rails project; optional, Sentry is off when empty, which the Kamal `pre-connect` hook allows) | api (Kamal secret, GitHub environment secret in `staging` and `production`) |
| `API_PROXY_TOKEN` (shared secret that lets Rails trust the visitor IP the web app forwards, [rewrites](frontend.md#rendering-and-data-fetching); optional: without it in both places, Rails uses the connecting IP. A different value per environment, and the same value in GitHub and in Vercel for that environment. The only web host that may have it is Vercel: elsewhere a visitor controls `X-Forwarded-For`) | api (Kamal secret, GitHub environment secret in `staging` and `production`), web (Vercel Preview and Production, server-side only) |
| `UNLIMITED_TRACKING_EMAILS` (comma-separated account emails with no limit on links with analytics on, [shorten](product.md#shorten-a-url); case-insensitive; optional: unset means everyone has the limit. A secret only to keep the owner's email out of the repo; set it in each environment where the owner has an account) | api (Kamal secret, GitHub environment secret in `staging` and `production`; dev reads it from the environment) |
| `NEXT_PUBLIC_SENTRY_DSN` (Next.js project; inlined at build time, public by design) | web (Vercel Production and Preview) |
| `SENTRY_AUTH_TOKEN` (organization token for source map upload), `SENTRY_ORG`, `SENTRY_PROJECT` (slugs) | web (Vercel Production and Preview, build time only; without the token nothing is uploaded) |
| `NEXT_PUBLIC_GIT_SHA` (not a Vercel env var: `web/next.config.ts` copies Vercel's `VERCEL_GIT_COMMIT_SHA`) | web (Sentry `git_sha` tag) |
| `MISSION_CONTROL_USER`, `MISSION_CONTROL_PASSWORD` | api (HTTP basic auth for `/jobs`) |
| `ALLOWED_ORIGINS` (comma-separated `Origin` allowlist for state-changing requests: production `https://console.cellow.space`; staging `https://console-staging.cellow.space` plus the Vercel preview pattern `https://url-shortener-*-seelowbeis-projects.vercel.app`, where `*` matches letters, digits and hyphens within one DNS label; an outsider could register a vercel.app project name that fits the pattern, so production never gets it; dev defaults to `http://localhost:3001`. `APP_ORIGIN` stays separate because it is one origin used to build URLs) | api (Origin check, [API](api.md#api-endpoints); clear value in `config/deploy.<destination>.yml`, required in production) |
| `API_ORIGIN` (server-side only, used by rewrites and server-side fetches; Vercel Preview `https://go-staging.cellow.space`, Production `https://go.cellow.space`) | web |
| `NEXT_PUBLIC_APP_ENV` (`development`/`staging`/`production`; not a Vercel env var: `web/next.config.ts` derives it from Vercel's `VERCEL_ENV`, Production → `production`, Preview (staging and PR previews) → `staging`, anything else → `development`; an explicit env var overrides it) | web (staging banner) |
| `NEXT_PUBLIC_APP_VERSION` (not a Vercel env var: `web/next.config.ts` reads the repo-root `version.txt` at build time, which needs the Vercel project's "Include files outside the root directory in the Build Step" left on; an explicit env var overrides it) | web (footer) |
| `NEXT_PUBLIC_SHORT_HOST` (display only, e.g. the domain hint in the alias input) | web |
| `NEXT_PUBLIC_LEGAL_BASE_URL` (where the hosted terms and privacy policy live, as `<base>/terms` and `<base>/privacy`, on the `cellow.space` site outside this repo: Production `https://cellow.space/url-shortener`, Preview and local `https://main-staging.cellow.space/url-shortener`; inlined at build time; the footer links are hidden when it's unset) | web (Vercel Production and Preview) |
| `aws:profile` (your local AWS CLI profile; the credentials stay in `~/.aws`, never in config) | infra (Pulumi config, local only, not in CI) |
| `tailscaleAuthKey`, `cloudflare:apiToken` | infra (Pulumi config secrets, committed in `Pulumi.<stack>.yaml` as `secure:` ciphertext that only Pulumi Cloud can decrypt) |
| `aws:region`, `aws:allowedAccountIds` (the workload account, so Pulumi can't touch any other), `cloudflareZoneId`, `shortHost`, `appHost`, `vercelCname`, `instanceType`, `volumeSizeGb`, `availabilityZoneIndex`, `elasticIp`, `running` | infra (Pulumi config, committed in `Pulumi.<stack>.yaml`) |
| `sshPublicKey` (deploy key, a separate pair per environment) | infra (Pulumi config) |
| `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` | GitHub Actions environment secrets, `staging` and `production` (Tailscale for deploys) |
| `KAMAL_SSH_PRIVATE_KEY` | GitHub Actions environment secret (that environment's deploy key) |
| `RELEASE_APP_ID`, `RELEASE_APP_PRIVATE_KEY` | GitHub Actions (GitHub App used by release-please) |
| `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` | GitHub Actions environment secrets, `staging` and `production` (Vercel CLI deploys) |
| `VERCEL_AUTOMATION_BYPASS_SECRET` (Vercel's Protection Bypass for Automation, sent as the `x-vercel-protection-bypass` header) | GitHub Actions `staging` environment (Playwright against `console-staging`, [Vercel](infrastructure.md#vercel)) |
| `APP_VERSION`, `GIT_SHA` | api (build args, from `version.txt` and the commit: `pipeline.yml` in CI, `builder.args` in `config/deploy.yml` for laptop builds; also the Sentry release and `git_sha` tag) |
