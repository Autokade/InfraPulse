#!/usr/bin/env bash
# Generates ansible/inventory/dev.json from the dev environment's Terraform outputs.
# Needs ACR_LOGIN_SERVER in the environment (scripts/env.sh or Jenkins global var).
set -euo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel)
OUT="$REPO_ROOT/ansible/inventory/dev.json"
KNOWN_HOSTS="$HOME/.ssh/known_hosts_infrapulse"
TF="terraform -chdir=$REPO_ROOT/terraform/envs/dev"

: "${ACR_LOGIN_SERVER:?ACR_LOGIN_SERVER must be set}"

# Output folder holds only generated (git-ignored) files, so a fresh clone lacks it
mkdir -p "$(dirname "$OUT")"

VMS=$($TF output -json vms)
IDENTITY_CLIENT_ID=$($TF output -raw app_identity_client_id)
TENANT_ID=$($TF output -raw tenant_id)

if [ "$(echo "$VMS" | jq 'length')" -eq 0 ]; then
  echo "No VMs in Terraform state (vms_enabled=false?). Create them first." >&2
  exit 1
fi

# Azure reuses public IPs across rebuilds: forget old keys for the current IPs.
# ansible.cfg uses accept-new: trust a new host's key, refuse a key that changes later.
# The folder may not exist yet (e.g. a fresh Jenkins home); SSH requires 700
mkdir -p "$(dirname "$KNOWN_HOSTS")"
chmod 700 "$(dirname "$KNOWN_HOSTS")"
touch "$KNOWN_HOSTS"
for ip in $(echo "$VMS" | jq -r '.[].public_ip'); do
  ssh-keygen -R "$ip" -f "$KNOWN_HOSTS" >/dev/null 2>&1 || true
done

echo "$VMS" | jq \
  --arg acr "$ACR_LOGIN_SERVER" \
  --arg client_id "$IDENTITY_CLIENT_ID" \
  --arg tenant "$TENANT_ID" \
  '{
    all: {
      vars: {
        ansible_user: "azureuser",
        ansible_ssh_private_key_file: "~/.ssh/infrapulse_ed25519",
        acr_login_server: $acr,
        app_identity_client_id: $client_id,
        azure_tenant_id: $tenant
      },
      children: (to_entries | map({
        key: .key,
        value: { hosts: { ("infrapulse-dev-" + .key): {
          ansible_host: .value.public_ip,
          private_ip:   .value.private_ip
        } } }
      }) | from_entries)
    }
  }' > "$OUT"

echo "Wrote $OUT"
cat "$OUT"
