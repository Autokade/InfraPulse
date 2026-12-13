# Chaos experiments

Each experiment states a hypothesis, breaks one thing in **dev only**, and restores it
automatically when it ends (including on Ctrl+C).

Run `chaos/load.sh start` first so the SLO ratios have traffic; `chaos/load.sh stop` afterwards.

| Experiment | Script | Hypothesis | Result |
|---|---|---|---|
| 1. Database outage | `db-outage.sh [10m]` | /readyz 503 at once; ApiErrorBudgetFastBurn and ApiLatencyBudgetFastBurn fire within ~5 min; both resolve ~5-10 min after recovery | _pending_ |

## Recording a result

Note start/stop times, when each alert went PENDING/FIRING/resolved (Prometheus /alerts,
Alertmanager), and anything unexpected. Unexpected results are the valuable ones:
fix the system or the alert, then rerun.
