#!/usr/bin/env bash
# Opens an SSH tunnel to the monitoring VM: localhost:3000 = Grafana, localhost:9090 = Prometheus.
# Ctrl+C to close. Fails loudly if the ports are already taken.
set -euo pipefail
REPO_ROOT=$(git rev-parse --show-toplevel)
MON_IP=$(jq -r '.all.children.monitoring.hosts[].ansible_host' "$REPO_ROOT/ansible/inventory/dev.json")
echo "Tunnel to $MON_IP - Grafana: http://localhost:3000  Prometheus: http://localhost:9090  Alertmanager: http://localhost:9093  (Ctrl+C to close)"
exec ssh -i ~/.ssh/infrapulse_ed25519 \
  -o UserKnownHostsFile=~/.ssh/known_hosts_infrapulse \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=30 \
  -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093 \
  azureuser@"$MON_IP"
