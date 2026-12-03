# infra

Pulumi (TypeScript) program for the AWS network + EC2 VM and the Cloudflare DNS records of one environment. Design: [docs/spec/infrastructure.md](../docs/spec/infrastructure.md#infrastructure-pulumi).

Stacks: `staging` (stopped when not in use) and `prod` (always running, with an Elastic IP and the S3 backup bucket). State is in Pulumi Cloud. `pulumi up` runs only from a laptop; CI only type-checks this folder.

```bash
pnpm install
pnpm typecheck                                  # tsc --noEmit
pnpm format:check                               # Prettier
pnpm staging:start                              # start staging, wait for /up, deploy latest main
pnpm staging:stop                               # stop staging
STAGING_RUNNING=true pulumi preview -s staging  # preview while staging is running
pulumi preview -s prod                          # preview prod
```

`Pulumi.staging.yaml` commits `running: "false"`, so a plain `pulumi preview` / `pulumi up -s staging` plans a stop. `STAGING_RUNNING=true|false` overrides it (staging stack only); the pnpm scripts set it for you.

## Config

AWS credentials come from an AWS CLI profile on your laptop (`aws configure sso`), never from the Pulumi config. Values are committed in `Pulumi.<stack>.yaml`, secrets only as `secure:` ciphertext. For a new stack, set these (`-s <stack>`):

```bash
pulumi config set aws:profile <your-aws-cli-profile>
pulumi config set --secret cloudflare:apiToken <token>
pulumi config set sshPublicKey "$(cat ~/.ssh/url-shortener-<stack>-deploy.pub)"
pulumi config set --secret tailscaleAuthKey <tskey-auth-...>
```

Creating the `prod` stack (`Pulumi.prod.yaml` already holds its non-secret config):

```bash
pulumi stack init prod
pulumi config set -s prod --secret cloudflare:apiToken <token>
pulumi config set -s prod sshPublicKey "$(cat ~/.ssh/url-shortener-prod-deploy.pub)"
pulumi config set -s prod --secret tailscaleAuthKey <tskey-auth-...>
pulumi preview -s prod
pulumi up -s prod
```

Mail DNS for Mailjet (prod only; staging sends from the same domain). Copy the DKIM value and the domain-ownership TXT record from Mailjet's sender-domain page, then:

```bash
pulumi config set -s prod mailjetDkimKey "k=rsa; p=..."
pulumi config set -s prod --path 'mailjetOwnershipRecord.name' <name-mailjet-shows>.cellow.space
pulumi config set -s prod --path 'mailjetOwnershipRecord.value' <value-mailjet-shows>
pulumi config set -s prod mailDns true
pulumi preview -s prod   # 4 TXT records: SPF, DKIM, ownership, DMARC
pulumi up -s prod
```

Then click "verify" in Mailjet. If `cellow.space` ever gets another SPF record, merge it into this one: a domain may only have one.

Prod's outputs: `publicIp` (the Elastic IP), `shortHost`, `instanceId`, `tailscaleHost` (`url-shortener-prod`) and `bucketName` (`url-shortener-backups-<account-id>`, for the backup accessory). Staging has no `bucketName`, so its preview warns that the undefined output won't show.

Each stack has its own deploy key pair, so staging and prod never share a private key. Staging's is `~/.ssh/url-shortener-deploy` (it predates the naming), prod's is `~/.ssh/url-shortener-prod-deploy`. `~/.ssh/config` maps `url-shortener-prod` to the prod key and every other `url-shortener-*` host to the staging key.

The Tailscale auth key must be single-use, pre-approved, tagged `tag:server` and expire in 1 day. Like the rest of `cloud-init.yaml`, it's only read on the VM's first boot. Changes to `user_data` are ignored afterwards, so a new key or cloud-init edit only applies to a rebuilt VM.

## Operations

- **Start staging:** `pnpm staging:start`. It starts the VM if AWS says it's stopped, runs `pulumi up` with `STAGING_RUNNING=true` (new public IP; `go-staging` is pointed at it), waits up to 5 minutes for `/up`, then runs `pipeline.yml` on `main` to deploy what was merged while it was stopped. **Stop it** (only its disk is billed): `pnpm staging:stop`. It runs `pulumi up` with `STAGING_RUNNING=false`, then checks in AWS that the VM stopped, and stops it if not. Both need the AWS CLI. If either is interrupted, run it again.
- **Never refresh a stopped staging** (`pulumi refresh`, `pulumi up --refresh`). A stopped VM has no public IP, so `associatePublicIpAddress` reads as false, which can plan a VM replacement and lose its disk.
- **Insufficient capacity** in an AZ: `pulumi config set availabilityZoneIndex 1 && pulumi up`. This moves the subnet, so the VM is replaced.
- **Emergency shell** without Tailscale: `aws ssm start-session --target "$(pulumi stack output instanceId)"` (needs the Session Manager plugin for the AWS CLI).
- **Rebuild the VM:** `pulumi up --replace <instance-urn>`, with a fresh `tailscaleAuthKey` set first. A newer Ubuntu image never replaces it on its own. In prod the Elastic IP moves to the new VM, so DNS doesn't change.
