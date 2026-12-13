#!/usr/bin/env bash
# Prints a JSON list of every public IP this network exits through, as /32 CIDRs,
# e.g. ["112.196.126.3/32","117.203.246.44/32"].
# Some networks (campus/hostel, multi-WAN) spread connections across several
# public IPs, so one lookup is not enough: sample several services many times.
set -euo pipefail

SAMPLES=${SAMPLES:-10}

for i in $(seq 1 "$SAMPLES"); do
  for svc in https://api.ipify.org https://ifconfig.me https://icanhazip.com; do
    curl -s --max-time 5 "$svc" || true
    echo
  done
done \
  | grep -E '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' \
  | sort -u \
  | jq -R . \
  | jq -sc 'map(. + "/32")'
