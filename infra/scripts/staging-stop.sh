#!/usr/bin/env bash
# Stop staging, then check in AWS that the VM really stopped.
# Yours to run from infra/ (`pnpm staging:stop`): agents never apply infrastructure.
# Spec: docs/spec/infrastructure.md#aws-ec2-vm-rails
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/staging-lib.sh

# Stops the VM and removes the short-host DNS record. Asks for confirmation as usual.
if ! STAGING_RUNNING=false pulumi up -s staging; then
  echo "pulumi up didn't finish, so staging may be half stopped. Run pnpm staging:stop again." >&2
  exit 1
fi

# Pulumi plans no stop when it already records the VM as stopped, and the VM would keep billing.
state=$(vm_state)
if [ "$state" != "stopped" ]; then
  echo "Pulumi is done but the VM is $state; stopping it ..."
  if [ "$state" = "pending" ]; then ec2 wait instance-running; fi
  ec2 stop-instances > /dev/null
  ec2 wait instance-stopped
fi
echo "Staging is stopped."
