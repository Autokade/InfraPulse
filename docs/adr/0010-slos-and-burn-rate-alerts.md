# ADR 0010: SLOs with multi-window burn-rate alerts, unit-tested

Date: 2026-12-14
Status: Accepted

## Decisions

- **SLOs for the API** (30-day window, `/metrics` excluded):
  - Availability: 99% of requests non-5xx (error budget 1%).
  - Latency: 95% of requests within 250 ms (budget 5%; uses the 0.25 s histogram bucket).
- **Multi-window, multi-burn-rate alerts** (Google SRE Workbook) replace the threshold alerts
  `ApiHighErrorRatio` and `ApiHighLatencyP95`:
  - Fast burn 14.4x over 1h AND 5m, for 2m: critical (budget gone in ~2 days).
  - Slow burn 6x over 6h AND 30m, for 15m: warning (budget gone in ~5 days).
  - The long window proves significance; the short window makes alerts resolve soon after a fix.
- **Recording rules** pre-compute each ratio over 5m/30m/1h/6h.
- **Alert rules are unit-tested** with `promtool test rules` (synthetic metric histories with
  expected firing times), locally and as a stage in `infrapulse-deploy-app` before any VM is touched.

## Consequences and limitations

- Prometheus retention is 3 days, so 30-day compliance and "budget remaining" can't be computed;
  burn-rate alerting still works (longest window 6h). Longer retention or remote storage would fix it.
- Low traffic makes ratios jumpy: a few failed requests out of a handful is a high ratio. Acceptable
  for a demo; production SLOs often add a minimum-traffic condition.
- The pipeline runs promtool via the host Docker socket; bind-mounting `$WORKSPACE` would point
  at a host path that doesn't exist, so `--volumes-from infrapulse-jenkins` shares Jenkins' volume.

## Addendum: latency SLI counts successful requests only

Chaos experiment 1 (ADR 0011) paged twice for one outage: failed requests (2 s timeouts) were
also counted as slow. The latency histogram now has a `status` label and the latency SLI
excludes 5xx (`status!~"5.."`). Unit tests prove slow failed requests don't fire the latency
alert and slow successful ones do. The rules are backward compatible: without the label,
`status!~"5.."` matches every series.
