# URL Shortener

A URL shortener: short links on `go.cellow.space`, a dashboard on `console.cellow.space`, and click analytics from PostHog.

> **Status:** work in progress. The walking skeleton (build steps 1.1–1.9) runs on staging with automated deploys. Production runs on `go.cellow.space` with nightly Postgres backups to S3, and releases ship through release-please and an approved production deploy, with a manual rollback workflow, and errors and uptime are monitored with Sentry and UptimeRobot (steps 2.1–2.9, latest release `v0.2.0`). Short links (step 3), accounts with email and password or Google login (step 4), the dashboard to list, edit, disable, delete and QR-code links (step 5), server-side click capture in PostHog for account links (step 6), per-link click stats for the link's owner (step 7) and the Google Safe Browsing check with a warning page for flagged links (step 8) are built. Polish and `v1.0.0` (step 9) are in progress. See the [build order](SPEC.md#build-order).

## Stack

- **API and redirects:** Rails 8.1 API ([`api/`](api/README.md)) on Ruby 4.0.10, with PostgreSQL 17, Solid Queue and Solid Cache
- **Frontend:** Next.js App Router ([`web/`](web/)), Tailwind v4, shadcn/ui, a typed client generated from the API's OpenAPI spec
- **Analytics:** PostHog, with server-side click capture and HogQL queries
- **Infrastructure:** AWS EC2 (`t4g`, Singapore) deployed with Kamal, Next.js on Vercel, Cloudflare DNS, all created with Pulumi ([`infra/`](infra/README.md))

Everything runs on free tiers except the domain and the AWS VMs (about $20/month, with staging stopped when not in use).

## Architecture

```text
Browser ──► Next.js on Vercel (console.cellow.space)
              │  /api/* rewritten (proxied) ──────────────┐
              ▼                                           ▼
Visitor ──► GET go.cellow.space/:code ──► kamal-proxy ──► Rails API (AWS EC2 t4g, Docker)
                                                           │   302 (or 404 / unsafe-link warning)
                                                           │   + enqueue ClickJob if analytics is on
                                         Solid Queue ──────┼──► PostHog capture
                                         Stats request ────┼──► PostHog Endpoints (HogQL), cached 60 s
                                         Link create/edit ─┼──► Google Safe Browsing (2 s, fails open)
                                         Nightly rescan ───┼──► Google Safe Browsing (batches of 500)
                                         Hourly purge ─────┼──► delete anonymous links after 7 days
                                                           ├──► Postgres 17 (Kamal accessory, same VM)
                                         Nightly backup ───┴──► pg_dump to S3
```

- Rails serves the short domain directly, so a redirect does one indexed lookup and never waits on a third party.
- The browser only talks to `console.cellow.space`. Next.js proxies `/api/*` to Rails, so the session cookie is first-party and no CORS is needed.
- No raw IP is stored or logged; visitors are identified by a daily-salted hash.
- Links made without an account are never tracked and expire after 7 days. An account's links never expire, and clicks are tracked only for links with analytics switched on (off by default, at most 3 per account).
- Click stats are only shown to a link's owner; there is no public stats page.
- Links are checked with Google Safe Browsing when created or edited and rescanned nightly; a flagged link shows a warning page instead of redirecting.

## Auth

- Rails owns accounts and sessions; Next.js has no auth library and calls the auth endpoints through the `/api` rewrite.
- The session cookie is first-party and host-only on the console origin: `HttpOnly`, `SameSite=Lax`, expiring with the 30-day session, named `__Host-session_id` (`Secure`) in staging and production and `session_id` in development. It never reaches the short-link domain.
- Google login only verifies the ID token Google issued; Rails sends Google nothing about the user.
- Creating an account, with a password or a first Google login, means confirming the person is 18 or over and agreeing to the terms of use and the privacy policy. A notice on the sign-up and login pages says so (there's no checkbox), and Rails stores the time of that agreement in `users.legal_accepted_at`.

## Repository layout

```text
api/                 Rails API (+ Kamal config in config/deploy*.yml and .kamal/)
web/                 Next.js app
infra/               Pulumi TypeScript program (run from a laptop only)
docs/spec/           design docs: product, api, backend, frontend, infrastructure, delivery, config
SPEC.md              overview, architecture, build order
docker-compose.yml   dev Postgres 17 on localhost:5433
.github/workflows/   ci.yml, pipeline.yml (build + deploys), rollback.yml, pr-title.yml
```

## Local development

Needs Docker, Ruby 4.0.10 and Node 26 with pnpm.

```bash
docker compose up -d --wait db   # Postgres on localhost:5433
```

```bash
cd api && bin/rails db:prepare && bin/rails server   # API on localhost:3000
```

```bash
cd web && pnpm install && pnpm dev   # web on localhost:3001; /api/* goes to API_ORIGIN (default localhost:3000)
```

Or start Postgres, Rails and Next.js in the background with `make dev-server-start` (logs in `tmp/dev/`, stop with `make dev-server-stop`). To try accounts locally, open `http://localhost:3001/signup` and sign up with any email and a password of at least 12 characters; you land on the home page.

Tests and linters for each app are listed in [`AGENTS.md`](AGENTS.md#commands) and the app READMEs.

## Delivery

- Every PR runs CI (`api`, `web`, `e2e` and `infra` jobs plus a Conventional Commits title check); all are required on `main`. The `e2e` job runs a Playwright happy path against the production API image.
- A merge to `main` builds one ARM64 image and deploys it to staging (Kamal + Vercel), followed by a smoke test and the same Playwright test against staging.
- Production deploys of that same image come from merged release-please PRs, after manual approval (build step 2).

Details: [docs/spec/delivery.md](docs/spec/delivery.md).

## Docs

| Doc | Covers |
|---|---|
| [SPEC.md](SPEC.md) | Overview, architecture, build order |
| [Product](docs/spec/product.md) | Features and acceptance criteria |
| [API and data model](docs/spec/api.md) | Tables, endpoints, error shape |
| [Backend](docs/spec/backend.md) | Rails structure, redirect path, jobs |
| [Frontend](docs/spec/frontend.md) | Next.js routes, API client, UI |
| [Infrastructure](docs/spec/infrastructure.md) | Pulumi, EC2, Kamal, Vercel, DNS |
| [Delivery](docs/spec/delivery.md) | Tests, CI, environments, releases |
| [Config](docs/spec/config.md) | Every environment variable and where it lives |
| [AGENTS.md](AGENTS.md) | Commands and conventions for coding agents |
