# Chaos experiments

Each experiment states a hypothesis, breaks one thing in **dev only**, and restores it
automatically when it ends (including on Ctrl+C).

Run `chaos/load.sh start` first so the SLO ratios have traffic; `chaos/load.sh stop` afterwards.

| Experiment | Script | Hypothesis | Result |
|---|---|---|---|
| 1a. Database outage (10m), before fix | `db-outage.sh 10m` | Burn-rate alerts fire within ~5 min | **Failed.** 30 s pool waits exhausted the worker threads; `/metrics` couldn't be scraped, so the SLO alerts had **no data**. `TargetDown{job=api}` fired instead (~2.5 min). API recovered ~4 min after the DB returned; latency alerts reacted only after recovery. See ADR 0011 |
| 1b. Database outage (5m), after fix | `db-outage.sh 5m` | Same | **Passed.** Stopped 20:15:06; `ApiErrorBudgetFastBurn` FIRING before 20:20 (during the outage); `TargetDown` stayed INACTIVE; restored 20:20:25; resolved 20:26:06 (~5.7 min). `ApiLatencyBudgetFastBurn` also fired (failed requests count as slow; see ADR 0011) |

## Recording a result

Note start/stop times, when each alert went PENDING/FIRING/resolved (Prometheus /alerts,
Alertmanager), and anything unexpected. Unexpected results are the valuable ones:
fix the system or the alert, then rerun.
