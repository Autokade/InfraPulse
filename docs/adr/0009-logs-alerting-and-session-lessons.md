# ADR 0009: Logs, alerting, and lessons from running it

Date: 2026-12-14
Status: Accepted

## Decisions

1. **Logs: Loki (monitoring VM) + Grafana Alloy (both VMs).**
   - Promtail is deprecated; Alloy is its successor.
   - Alloy discovers containers via the Docker socket and labels logs with `host`, `service`,
     `container`, `project`. Socket access is root-equivalent on each VM (same trade-off as ADR 0006).
   - Loki listens on the monitoring VM's private IP only; 72h retention enforced by the compactor.

2. **Alerting: Prometheus rules + Alertmanager.**
   - Six rules: TargetDown, ApiHighErrorRatio (with a minimum-traffic guard), ApiHighLatencyP95,
     HostLowDiskSpace, HostLowMemory, HostHighIOWait (the ADR 0008 incident, now detected automatically).
   - Rules are validated with `promtool`, the Alertmanager config with `amtool`, before deployment.
   - Loki and Alertmanager are scrape targets, so TargetDown covers the monitoring stack itself.
   - Critical alerts inhibit warnings for the same host.
   - Verified end to end: stopping node_exporter took TargetDown PENDING -> FIRING (2 min) ->
     Alertmanager, and back to resolved after restarting it.
   - No external receiver yet: alerts are visible in the Alertmanager UI and on the dashboard.

3. **Grafana admin password** comes from a file outside the repo (`~/.infrapulse/secrets`),
   mounted into Jenkins as a Docker secret. Same password on every VM; reset in Grafana's
   database when the file changes (Grafana only reads it on first start).

## Lessons from running it

- **The nightly cleanup had silently stopped.** Its cron trigger lived in the Jenkinsfile, so
  it was registered only when the job ran; Job DSL regenerates job config on every Jenkins
  start and erased it. Fix: the trigger is defined in `casc.yaml`. Lesson: test safety nets
  after every change to the system they live in, not only once.
- **Slow first starts on small VMs** (Grafana migrations, Alloy on the 1 GB app VM) exceeded
  readiness checks; timeouts are now 2 minutes. Alerts on these services need a grace period.
- **A stale SSH tunnel to a deleted VM held local ports** and silently swallowed connections.
  `scripts/tunnel.sh` uses `ExitOnForwardFailure` (fail loudly) and `ServerAliveInterval`
  (notice dead VMs).
- A fixed-time cleanup doesn't know whether someone is working; a keep-alive flag or
  "older than N hours" rule would be better.

## Addendum: parameters too

The same mechanism also erased job **parameters** declared in Jenkinsfiles (jobs showed
"Build Now" after a restart). All parameters and the cleanup trigger now live in
`jenkins/casc.yaml`. Rule: anything Job DSL doesn't define is reset on every Jenkins start,
so job-level settings belong in JCasC, and Jenkinsfiles only declare build behaviour.
