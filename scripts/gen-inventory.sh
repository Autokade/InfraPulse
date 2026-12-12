#!/usr/bin/env bash
# Generates ansible/inventory/dev.json from the dev environment's Terraform outputs.
set -euo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel)
OUT="$REPO_ROOT/ansible/inventory/dev.json"
KNOWN_HOSTS="$HOME/.ssh/known_hosts_infrapulse"

VMS=$(terraform -chdir="$REPO_ROOT/terraform/envs/dev" output -json vms)

if [ "$(echo "$VMS" | jq 'length')" -eq 0 ]; then
  echo "No VMs in Terraform state (vms_enabled=false?). Create them first." >&2
  exit 1
fi

# Azure reuses public IPs across rebuilds, so a new VM can appear at an IP whose old
# host key we remember. Forget keys for the current IPs; SSH then accepts the new key
# on first connect (accept-new in ansible.cfg) but still refuses keys that CHANGE later.
touch "$KNOWN_HOSTS"
for ip in $(echo "$VMS" | jq -r '.[].public_ip'); do
  ssh-keygen -R "$ip" -f "$KNOWN_HOSTS" >/dev/null 2>&1 || true
done

# One group per role (app, monitoring), one host per group, named after the VM
echo "$VMS" | jq '{
  all: {
    vars: {
      ansible_user: "azureuser",
      ansible_ssh_private_key_file: "~/.ssh/infrapulse_ed25519"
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
