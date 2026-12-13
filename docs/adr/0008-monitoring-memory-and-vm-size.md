# ADR 0008: Monitoring stack memory - container limits and VM size

Date: 2026-12-13
Status: Accepted

## Context

Grafana 13 never became healthy on the 1 GB free-tier monitoring VM with a 200 MB,
then 256 MB container limit. Measurements, not guesses:

- No OOM kills, no restarts, ~165 MiB RSS, CPU credits healthy, steal 0%.
- `top`: 92.8% iowait. `vmstat`: ~128 MB/s of continuous disk READS, near-zero swap in/out.
- `/proc/pressure/io`: tasks stalled on I/O >70% of the time.

Cause: container memory limits include page cache. Grafana's binary and bundled plugins
(hundreds of MB) could not stay cached inside the limit, so the kernel kept evicting and
re-reading them (page-cache thrashing), saturating the P6 disk (~240 IOPS guaranteed).
Startup also tried to download ~20 plugins from grafana.com, which timed out.

## Decisions

- Grafana: no plugin pre-install, no built-in alerting (Prometheus + Alertmanager instead),
  no live streaming; `mem_limit` 512m.
- Every monitoring container: `memswap_limit` = `mem_limit` (no swap). A container that
  runs out of memory should fail fast and restart visibly, not thrash.
- `GOMEMLIMIT` set below each Go service's limit so its garbage collector works harder before the limit.
- Monitoring VM resized to `Standard_B2als_v2` (4 GB, ~$0.025/h from student credit).
  Raising the container limit alone fixed Grafana even on 1 GB, but left the VM with
  ~10 MB free, and logs (Loki + Alloy) and Alertmanager still had to fit.
- App VM stays on the free tier.
- Dashboard CPU panel excludes iowait; a separate iowait panel shows disk bottlenecks.

## Consequences

- Monitoring costs ~10 cents per 4-hour session instead of $0. Still no credit card.
- Lesson: a container that is slow but not killed is often at its memory limit, with the
  cost showing up as disk reads, not CPU or swap. Check iowait and `vmstat bi`.
- Grafana's first start (database migrations) takes up to ~1 minute; health checks and
  future alerts on Grafana need a grace period.
