#!/usr/bin/env bash
# Steady background traffic on the app VM (~5 req/s to /items), so SLO ratios have data.
# The loop runs under the name "infrapulse-load"; stop/status find it by that name.
# The pattern is written '[i]nfrapulse-load' so pkill/pgrep can't match their own command line.
# Usage: chaos/load.sh start | stop | status
set -euo pipefail
case "${1:-}" in
  start)
    ansible app -m shell -a "nohup sh -c 'while true; do for i in 1 2 3 4 5; do curl -s -o /dev/null -m 5 localhost:8000/items & done; sleep 1; done' infrapulse-load >/dev/null 2>&1 &"
    echo "Load started (~5 req/s). Stop with: chaos/load.sh stop"
    ;;
  stop)
    ansible app -m shell -a "pkill -f '[i]nfrapulse-load'; true"
    echo "Load stopped."
    ;;
  status)
    ansible app -m shell -a "pgrep -af '[i]nfrapulse-load' || echo 'not running'"
    ;;
  *) echo "Usage: $0 start|stop|status" >&2; exit 1 ;;
esac
