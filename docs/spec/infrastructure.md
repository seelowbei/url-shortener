# Infrastructure and deployment

[← Spec overview](../../SPEC.md)

## Infrastructure (Pulumi)

Three layers, each with one owner:

| Layer | Tool | Changes |
|---|---|---|
| AWS resources | **Pulumi** (TypeScript, `/infra`) | Rarely; run by hand from your laptop |
| Server setup | **cloud-init**, passed by Pulumi | Once, when a VM is created |
| App containers | **Kamal** (`/api/config/deploy.yml` + destinations) | Staging on every merge to `main` while it's running, production on release ([environments and release flow](delivery.md#environments-and-release-flow)) |

### State and auth
- **State:** Pulumi Cloud, individual free plan (confirm it's still free). **Two stacks, `staging` and `prod`**, from the same code with different config ([environments and release flow](delivery.md#environments-and-release-flow)). Infra changes go to `staging` first. Secrets in the state are encrypted by Pulumi Cloud.
- **AWS auth:** resources live in a workload account of your AWS Organization (not the management account), and the stack config pins it in `aws:allowedAccountIds`. You sign in through IAM Identity Center (`aws sso login`) with an AWS CLI profile named in the stack config as `aws:profile`. AWS credentials never go in the repo or the Pulumi config. Region: `ap-southeast-1` (Singapore).
- **Cloudflare auth:** an API token with only *Zone → DNS → Edit* on the `cellow.space` zone, stored as the Pulumi secret `cloudflare:apiToken`.
- **`pulumi up` runs only from your laptop.** CI never holds AWS credentials and only type-checks `/infra` (`tsc --noEmit`).
- **Cost guardrails:** the account is on the AWS Paid plan with an AWS Budgets alert at **$20/month**. The design adds nothing that bills while idle beyond the disks and the prod Elastic IP: no NAT gateway, load balancer, RDS or CloudWatch extras. T4g instances use `standard` CPU credits, so CPU bursts are never billed.

### Resources (`/infra/index.ts`)

Each stack creates its own copy. Names below carry the stack suffix (`-staging` / `-prod`), and sizes come from stack config.

| Resource | Details |
|---|---|
| VPC + internet gateway + route table | `10.0.0.0/16`, default route through the internet gateway. One VPC per stack, so the two environments are fully separate. |
| Public subnet | `10.0.1.0/24`, in the availability zone picked by `availabilityZoneIndex` (AZs sorted by name), to work around "insufficient capacity" |
| Security group | Ingress TCP **80, 443** from anywhere. **No port 22** (SSH goes over Tailscale). Egress: everything. |
| Instance role | IAM role + instance profile with `AmazonSSMManagedInstanceCore`, so SSM Session Manager works as emergency shell access without an open port. Prod adds put/list/get access to the backup bucket ([backups](#backups)). |
| Ubuntu image | Canonical's latest Ubuntu 24.04 arm64 image, read from its public SSM parameter `/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id`. The instance ignores later changes to it (`ignoreChanges: ["ami"]`), so a newer image doesn't replace the VM. |
| Instance | Graviton, from `instanceType`: **prod `t4g.small`** (2 vCPU, 2 GB), **staging `t4g.micro`** (2 vCPU, 1 GB), gp3 root volume (`volumeSizeGb`, 20 GB), encrypted. IMDSv2 only, with hop limit 2 so containers can use the instance role. `user_data` is the rendered cloud-init. Changes to it are ignored, because cloud-init only runs on first boot. |
| Public IP | **prod:** an Elastic IP (`elasticIp: true`), fixed for the life of the stack. **staging:** the instance's own public IP, which changes on every start. Pulumi re-reads it after each start. |
| Start/stop (staging) | `running: false` stops the VM: only its disk is billed, and the short-host record is removed. `running: true` starts it and points the record at the new IP. Prod always runs. `Pulumi.staging.yaml` commits `running: "false"`, so a plain `pulumi up` leaves staging stopped. The environment variable `STAGING_RUNNING=true\|false` overrides it (staging stack only), which is how `pnpm staging:start` / `staging:stop` switch it without editing a committed file. |
| Backup bucket | **prod only** (`backups: true`): S3 bucket `url-shortener-backups-<account-id>`, private (public access blocked, ACLs disabled, non-TLS requests denied), encrypted (SSE-S3), with a lifecycle rule deleting objects after 14 days and aborting unfinished multipart uploads after 1 day. The instance role may only put/list/get objects in it, never delete them (the lifecycle rule does that). Staging data is disposable seed data, so it has no backups. |
| DNS records | Cloudflare provider, in the `cellow.space` zone (`cloudflareZoneId`): an A record for `shortHost` → the public IP (TTL 60 s, since staging's changes), and a CNAME for `appHost` → the target Vercel shows for that domain (`vercelCname`). Both are DNS only (not proxied), so kamal-proxy gets its own Let's Encrypt certificate and redirects never pass through Cloudflare. |

**Stack outputs:** `publicIp`, `shortHost`, `instanceId`, `tailscaleHost` (`url-shortener-<stack>`), and in prod `bucketName`.

### cloud-init (`/infra/cloud-init.yaml`, templated)
- `unattended-upgrades` enabled, 2 GB swap file.
- Docker Engine installed from Docker's apt repository, so Kamal doesn't need to install it.
- A `deploy` user in the `docker` group with the deploy SSH public key (`sshPublicKey`). `PasswordAuthentication no`, `PermitRootLogin no`. The image's default `ubuntu` user has no SSH key.
- Tailscale: install it, then `tailscale up --authkey=<one-time key> --hostname=url-shortener-<stack>`.
  - The auth key is single-use, pre-approved, tagged `tag:server`, and expires after 1 day. It ends up in instance user data, so it must not be reusable. A stop/start keeps the node: Tailscale's state lives on the disk.

### Tailscale (private network for SSH)
- Your laptop and the VM join your tailnet. CI runners join as temporary nodes through `tailscale/github-action`, using an OAuth client and `tag:ci`.
- Access rules (Tailscale ACL): `tag:ci` and your user → `tag:server:22` only.
- Kamal destinations use the Tailscale hostnames `url-shortener-staging` and `url-shortener-prod`. Port 22 is never open to the internet.
- **Emergency access** if Tailscale breaks: SSM Session Manager (`aws ssm start-session --target <instanceId>`) or the EC2 serial console.

### Typical commands
```
cd infra && pulumi up -s staging                       # create or update infrastructure (staging first)
pulumi up -s prod                                      # then prod
pnpm staging:start                                     # start staging, wait for /up, run the pipeline on main
pnpm staging:stop                                      # stop staging, check in AWS that the VM stopped
STAGING_RUNNING=true pulumi preview -s staging         # preview while staging is running (otherwise it shows a stop)
pulumi up -s prod --replace <instance-urn>             # rebuild the VM (restore drill)
pulumi config set -s prod availabilityZoneIndex 1 && pulumi up -s prod   # insufficient-capacity retry
```

## Deployment

### AWS EC2 VM (Rails)
Created by Pulumi ([infrastructure](#infrastructure-pulumi)). Operational notes:
- **Type:** prod `t4g.small` (2 GB RAM), staging `t4g.micro` (1 GB RAM, enough for testing with the 2 GB swap). Both are ARM64 Graviton with 2 vCPU, running Ubuntu 24.04 arm64 in `ap-southeast-1`.
- **Cost:** about $18/month for prod (instance about $12.30, public IPv4 $3.60, 20 GB gp3 about $2). Staging costs about $2/month while stopped (disk only), plus about 1.3 cents per hour running. Check the figures in the AWS Pricing Calculator. The $100 of new-account credits covers roughly the first five months.
- **Ports 80/443** are opened by the security group only. Ubuntu's AWS image has no host firewall rules to change.
- **Staging is stopped when not in use** (`running: false`). `pnpm staging:start` (from `infra/`) starts the VM if AWS says it's stopped (after an interrupted stop, Pulumi may still record it as running), runs `pulumi up` with `STAGING_RUNNING=true`, waits up to 5 minutes for `/up` (on the new IP directly, since local DNS may still cache the removed record), then runs the pipeline on `main` (`workflow_dispatch`) to deploy what was merged while it was stopped. `pnpm staging:stop` runs `pulumi up` with `STAGING_RUNNING=false`, then checks in AWS that the VM stopped, and stops it if not. Never refresh the stack while the VM is stopped: it has no public IP, so `associatePublicIpAddress` reads as false, which can plan a VM replacement. The data on its disk survives a stop.
- **SSH:** only over Tailscale, key-only login, as the `deploy` user.

### Kamal
- `config/deploy.yml` holds shared settings. **Destinations:** `config/deploy.staging.yml` and `config/deploy.production.yml` set the host (Tailscale name), proxy host (`shortHost`) and env, with secrets in `.kamal/secrets.<destination>`. Deploy with `kamal deploy -d staging|production`.
- One `web` role per VM. The image is built for `arm64` (native on Apple Silicon; in CI on GitHub's free `ubuntu-24.04-arm` runner for public repos).
- Registry: GitHub Container Registry (`ghcr.io/seelowbei/url-shortener`, private), free. `deploy.yml` sets `require_destination: true`, so nothing runs without `-d`.
- kamal-proxy: TLS through Let's Encrypt for `go.cellow.space` (staging: `go-staging.cellow.space`), health check on `/up`. Rails runs with `assume_ssl` + `force_ssl`, and `config.hosts` allows only `SHORT_HOST`, which is required: the app won't boot without it, so a missing value fails the deploy instead of allowing every host. `/up` is exempt from both, because the health check calls the container over plain HTTP by its internal address. The proxy container runs with Docker's `none` log driver (`proxy.run` in `deploy.yml`), because kamal-proxy logs every request with the client IP and has no option to stop it. That also drops its error lines; to debug the proxy, remove the option and reboot it. A deploy only starts the existing proxy container, so a `proxy.run` change takes effect after `bin/kamal proxy reboot -d <destination>` from the laptop, which takes the host offline for a few seconds.
- Env: `SOLID_QUEUE_IN_PUMA=true`, `WEB_CONCURRENCY=1`, `RAILS_MAX_THREADS=3`, `THRUSTER_LOG_REQUESTS=false` (Thruster's own request log would record the `X-Forwarded-For` IP), database pool 5, plus `APP_ENV`, `SHORT_HOST` and `ALLOWED_ORIGINS` per destination.
- kamal-proxy replaces any client-sent `X-Forwarded-For` with the real client IP. kamal-proxy passes a client-sent `Forwarded` or `Client-Ip` header through unchanged, so Rails ignores both: `Rack::Request.forwarded_priority = [:x_forwarded]` (`config/initializers/forwarded_headers.rb`), and `request.remote_ip` checks `X-Forwarded-For` before `Client-Ip`. Rails trusts private-network proxies by default, so that IP reaches `ClickJob`. For requests through the Next.js rewrite the connecting client is Vercel, so `Api::BaseController` takes the visitor's IP from `X-Client-Ip` when `X-Proxy-Token` matches `API_PROXY_TOKEN` ([rate limiting](backend.md#request-handling)). Direct API callers (smoke tests, curl) and redirects keep using the connecting IP.
- **Deploying from the laptop:** `.kamal/secrets.<destination>` only references environment variables (`KAMAL_REGISTRY_PASSWORD`, `SECRET_KEY_BASE`, `POSTGRES_PASSWORD`, `MAILJET_API_KEY`, `MAILJET_SECRET_KEY`, `POSTHOG_PROJECT_API_KEY`, `POSTHOG_SECRET_API_KEY`, `POSTHOG_PROJECT_ID`, `SAFE_BROWSING_API_KEY`, and the optional `SENTRY_DSN` and `API_PROXY_TOKEN`), so you export them from your password manager first. Each environment has its own deploy key pair (staging `~/.ssh/url-shortener-deploy`, prod `~/.ssh/url-shortener-prod-deploy`), and `~/.ssh/config` maps each Tailscale host to its key. In CI the same variables come from the GitHub environment's secrets, and the key goes into ssh-agent. An unset variable would silently become an empty secret, so the `.kamal/hooks/pre-connect` hook aborts `setup`, `deploy`, `redeploy`, `rollback`, `registry`, `env` and `accessory boot`/`reboot` if any name in the destination's secrets file is empty, except the optional two. Read-only commands (`app logs`, `accessory details`, …) skip the check.

### DNS (Cloudflare)
- The `cellow.space` domain (renewed yearly) uses Cloudflare's free DNS. The registrar only points the nameservers at Cloudflare.
- Short links look like `https://go.cellow.space/abc123`.

| | Short links (Rails, A record → VM) | Web (Next.js, CNAME → Vercel) |
|---|---|---|
| staging | `go-staging.cellow.space` | `console-staging.cellow.space` |
| production | `go.cellow.space` | `console.cellow.space` |

- Each Pulumi stack owns its two records ([resources](#resources-infraindexts)). Nothing for those hosts is set by hand in the Cloudflare dashboard.
- Records stay **DNS only** (grey cloud). Proxying through Cloudflare would put a third party in the redirect path and break kamal-proxy's Let's Encrypt HTTP challenge.
- The bare `cellow.space` has no A record and isn't managed by Pulumi. Its records are kept by hand in Cloudflare, because they serve more than this project:
  - the registrar's email forwarding (MX `eforward*.registrar-servers.com`);
  - Mailjet sending for both environments: one SPF record covering forwarding and Mailjet (`v=spf1 include:spf.efwd.registrar-servers.com include:spf.mailjet.com ~all`), DKIM at `mailjet._domainkey`, and DMARC at `_dmarc` (`p=none`, reports to Cloudflare's DMARC management);
  - a `google-site-verification` TXT record.
  A domain may have only one SPF record, so any new sender is added to the existing one.

### Postgres (Kamal accessory on the same VM)
- `postgres:17` accessory in `config/deploy.yml`, data on a host directory on the VM's root volume (`~deploy/url-shortener-db/data`). It's under the deploy user's home because Kamal creates the directory as `deploy`, which can't write to `/var/lib`.
- **Not exposed publicly:** no published port (or bound to `127.0.0.1` only). The app reaches it by container name on the Kamal Docker network. Port 5432 stays closed in the security group.
- One database server holds the primary, Solid Queue and Solid Cache databases (Rails 8.1 multi-database config). Solid Cache is capped (`max_size: 256.megabytes`), and Solid Queue clears finished jobs.
- Tuning for a VM shared with Rails: `max_connections=40` (each app container can open up to 15 connections, across 3 pools of 5, and a deploy briefly runs two), plus `shared_buffers=256MB` on prod (2 GB) and `128MB` on staging (1 GB).
- **Local access:** an SSH tunnel (`ssh -L 5433:127.0.0.1:5432 …`, with the port bound to localhost on the VM) for debugging from your laptop.
- Upgrades: pin the major version and change it on purpose, with dump → restore. Never `latest`.
- **Changing `POSTGRES_PASSWORD`:** Postgres stores the password on first start only. Change it inside the database first (`ALTER USER url_shortener PASSWORD '…'`), then update the GitHub secret and redeploy.

### Backups
- A `backup` Kamal accessory (small cron container) runs `pg_dump -Fc` nightly for each database and uploads to the **S3 backup bucket**, keeping 14 days (bucket lifecycle rule). It authenticates with the instance role through IMDSv2, so there are no long-lived access keys.
  - **Prod only**, in `config/deploy.production.yml`. Image: the official `postgres:17.<minor>-alpine<version>` (pinned), so `pg_dump` matches the server's major version. Bump it with the `db` accessory's major.
  - Its command is `.kamal/backup/entrypoint.sh`, mounted with Kamal `files:`. The script installs `aws-cli` from the image's Alpine package repository at container start, installs the crontab and runs busybox `crond` in the foreground.
  - The job, `.kamal/backup/backup.sh`, runs at **19:00 UTC (03:00 Singapore)**. It dumps each database in `BACKUP_DATABASES` (primary, cache, queue) to `s3://<bucket>/<database>/<UTC timestamp>.dump` and logs one line per database to the container log (`kamal accessory logs backup -d production`). A failed dump or upload stops the run with a non-zero exit.
  - It reaches the `db` accessory as `url-shortener-db` on the Kamal network, with `POSTGRES_PASSWORD` from the destination secrets. The AWS CLI gets the role's credentials from IMDSv2, which the hop limit of 2 makes reachable from containers.
  - Manual run: `kamal accessory exec backup -d production --reuse /usr/local/bin/backup`. Without `--reuse`, Kamal starts a fresh container that has no `aws-cli`.
- The backup is stored off the VM, so losing the VM or its disk is recoverable.
- **Restoring a dump:** `aws s3 cp s3://<bucket>/<database>/<timestamp>.dump .` with your SSO profile, then `pg_restore --no-owner --dbname=<database> <file>` into an empty database (`--clean --if-exists` to overwrite an existing one).
- **Restore drill:** `pulumi up --replace <instance-urn>` (new VM; the Elastic IP moves to it, so DNS doesn't change) → wait for cloud-init → `kamal setup` → `pg_restore` the latest dump → `kamal deploy`. **Not run yet:** steps 2.3 and 2.4 were verified with a local `pg_restore` only. Run it once before production holds real user data (before step 4, auth), then document it in the README.

### Vercel
- Next.js on the Hobby plan, one Vercel project from `/web`, with the custom domains `console.cellow.space` (production) and `console-staging.cellow.space` (staging alias). Custom domains are free on Hobby.
- Vercel only links a Preview domain to an existing Git branch, so `console-staging.cellow.space` is linked to a `staging` branch that **nobody pushes to**. The domain only moves when the pipeline aliases a staging deploy to it, through the Vercel REST API (`vercel alias` fails with a team-scoped token). Pushing to `staging` would hand the staging domain to that preview.
- **The Git integration builds nothing.** `vercel.json` turns off Git deploys for every branch (`"git": {"deploymentEnabled": false}`), so pushes don't use up Hobby's 100 deployments a day. Staging and production web deploys run from GitHub Actions with the Vercel CLI, so the web app and the API always ship together ([environments and release flow](delivery.md#environments-and-release-flow)).
- `API_ORIGIN` env var for the rewrites: the Vercel *Preview* environment points at the staging API, *Production* at the prod API. The rewrites read it at build time, so changing it needs a redeploy.
- `API_PROXY_TOKEN` env var for `src/proxy.ts`, set for *Preview* (staging's value) and *Production*: see [config](config.md). Vercel applies env var changes to new deployments only, so changing it needs a redeploy of the web app and of the API.
- **Deployment Protection stays on** (Vercel Authentication, standard protection). `console-staging.cellow.space` redirects to a Vercel login, because it writes to the staging API; only `console.cellow.space` is public. Automated checks against staging (the Playwright happy path in the pipeline) send the *Protection Bypass for Automation* secret in the `x-vercel-protection-bypass` header. The bypass is free on Hobby.

### Pipeline (GitHub Actions)
- `ci.yml`: tests ([testing and CI](delivery.md#testing-and-ci)) on every PR, plus `tsc --noEmit` for `/infra`. `pr-title.yml`: the Conventional Commits PR-title check.
- `pipeline.yml` (push to `main`: CI → build → staging → release-please → production) and `rollback.yml`: see [environments and release flow](delivery.md#environments-and-release-flow).
- Infrastructure changes are never applied from CI; `pulumi up` runs by hand ([infrastructure](#infrastructure-pulumi)).
