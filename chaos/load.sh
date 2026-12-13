#!/usr/bin/env bash
# Steady background traffic on the app VM (~5 req/s to /items), so SLO ratios have data.
# Usage: chaos/load.sh start | stop
set -euo pipefail
case "${1:-}" in
  start)
    ansible app -m shell -a "nohup sh -c 'while true; do for i in 1 2 3 4 5; do curl -s -o /dev/null -m 5 localhost:8000/items & done; sleep 1; done' >/dev/null 2>&1 & echo \$! > /tmp/infrapulse-load.pid"
    echo "Load started (~5 req/s). Stop with: chaos/load.sh stop"
    ;;
  stop)
    ansible app -m shell -a "kill \$(cat /tmp/infrapulse-load.pid) 2>/dev/null; rm -f /tmp/infrapulse-load.pid; true"
    echo "Load stopped."
    ;;
  *) echo "Usage: $0 start|stop" >&2; exit 1 ;;
esac
