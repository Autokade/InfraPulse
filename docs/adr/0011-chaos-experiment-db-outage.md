# ADR 0011: Chaos experiment 1 - database outage blinded the SLO alerts

Date: 2026-12-14
Status: Accepted

## Experiment

Stop Postgres on the app VM under ~5 req/s of load (`chaos/db-outage.sh`).
Hypothesis: /readyz returns 503, and the error- and latency-budget fast-burn alerts fire
within ~5 minutes, resolving 5-10 minutes after recovery.

## Run 1 (10-minute outage): hypothesis failed

- `/items` is a sync endpoint, so each request runs on FastAPI's worker threadpool (~40).
  With the DB gone, each request waited the connection pool's default **30 s** before failing.
  At 5 req/s every worker was busy within seconds.
- `/metrics` was also sync and queued behind them. **Prometheus scrapes timed out**, so no new
  samples arrived - including the 5xx counts. **The burn-rate alerts had no data and never fired.**
- `TargetDown{job="api"}` fired after ~2.5 min and covered the gap - by luck of design, with the
  wrong signal ("can't scrape" instead of "users get errors").
- After the DB returned (20:05:45), the request backlog took ~4 min to drain; the latency budget
  alert only started reacting after recovery.

## Fix

- Connection pool `timeout=2`: fail fast instead of holding a worker for 30 s.
- Database errors (`PoolTimeout`, `OperationalError`) return a deliberate **503**.
- `/healthz` and `/metrics` are `async`: they run on the event loop, not the threadpool, so
  liveness and monitoring survive worker exhaustion. (`/items` and `/readyz` stay sync: they
  call a blocking driver and must not run on the event loop.)
- Shipped through the normal pipeline (build, Trivy, deploy).

## Run 2 (5-minute outage, after the fix): hypothesis passed

| Time (UTC) | Event |
|---|---|
| 20:15:06 | Database stopped; 503s returned within ~2 s, five per second |
| before 20:20 | `ApiErrorBudgetFastBurn` FIRING - during the outage; `TargetDown` stayed INACTIVE |
| 20:20:25 | Database restored (4 s, vs 40 s in run 1 - the API wasn't clogged) |
| 20:26:06 | `ApiErrorBudgetFastBurn` resolved (~5.7 min: the 5-minute short window plus evaluation) |

Slow-burn alerts went PENDING but correctly did not fire (15 min `for`, 5 min outage).

## Lessons

1. **Monitoring must not share a bottleneck with the thing it monitors.** The metrics endpoint
   competed for the same worker threads as user requests.
2. **"No data" must page.** SLO alerts can't fire without samples; a generic `TargetDown`
   (or `absent()`) alert is the safety net.
3. **Fail fast.** Long timeouts turn a dependency outage into resource exhaustion.
4. **Open question - latency SLI:** failed requests (2 s timeouts) also counted as slow, so one
   outage paged twice. Measuring latency only on successful requests is a common refinement.

## Tooling note

`chaos/load.sh stop` lost track of the load loop (PID file missing); it now finds the loop by
process name (`infrapulse-load`) instead.
