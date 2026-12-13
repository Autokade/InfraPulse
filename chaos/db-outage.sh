#!/usr/bin/env bash
# Experiment 1: the database disappears.
# Hypothesis: /readyz -> 503 at once; /items requests fail with 5xx after the pool timeout
# (30 s) and are slow, so BOTH ApiErrorBudgetFastBurn and ApiLatencyBudgetFastBurn fire
# within ~5 minutes. After recovery, both resolve within ~5-10 minutes.
# Usage: chaos/db-outage.sh [duration, default 10m]   (Ctrl+C restores immediately)
set -euo pipefail
DURATION=${1:-10m}
COMPOSE=/opt/infrapulse/compose.yml

restore() {
  echo "$(date +%T) Restoring the database..."
  ansible app -m shell -a "docker compose -f $COMPOSE start db" >/dev/null
  echo "$(date +%T) Database restored. Watch the alerts resolve."
}
trap restore EXIT          # runs on normal exit, on error, and on Ctrl+C

ansible app -m shell -a "docker compose -f $COMPOSE stop db" >/dev/null
echo "$(date +%T) Database STOPPED. Restoring automatically in $DURATION (Ctrl+C to restore now)."
sleep "$DURATION"
