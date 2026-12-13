# Runbooks

One page per alert. Each alert's `runbook` annotation points here.

| Alert | Severity | Runbook |
|---|---|---|
| TargetDown | critical | [target-down.md](target-down.md) |
| ApiErrorBudgetFastBurn / SlowBurn | critical / warning | [api-errors.md](api-errors.md) |
| ApiLatencyBudgetFastBurn / SlowBurn | critical / warning | [api-latency.md](api-latency.md) |
| HostLowDiskSpace | warning | [disk-space.md](disk-space.md) |
| HostLowMemory | warning | [memory.md](memory.md) |
| HostHighIOWait | warning | [io-wait.md](io-wait.md) |

## Before any runbook

Run these from the repo root on the admin machine:

```bash
source scripts/env.sh            # venv, Azure subscription, admin IPs, Ansible config
./scripts/gen-inventory.sh       # inventory from current Terraform outputs
./scripts/tunnel.sh              # (separate terminal) Grafana :3000, Prometheus :9090, Alertmanager :9093
```

If `ansible ... -m ping` times out, the SSH rule may not include your current egress IP:
run `infrapulse-terraform-dev` with `ACTION=apply`, `VMS_ENABLED=true` to refresh it (ADR 0004).

## Silencing while you work

Alertmanager UI (http://localhost:9093) → **New Silence** → match `alertname` and `host`,
set a short duration (30-60 min), and write what you're doing in the comment.
Never silence without an end time.
