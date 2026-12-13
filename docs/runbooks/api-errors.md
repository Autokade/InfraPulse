# ApiErrorBudgetFastBurn / ApiErrorBudgetSlowBurn

**SLO:** 99% of API requests succeed (non-5xx) over 30 days; error budget 1% (ADR 0010).
**Fast burn (critical):** budget would be gone in ~2 days (14.4x, over 1h and 5m).
**Slow burn (warning):** budget would be gone in ~5 days (6x, over 6h and 30m).
Users are getting errors.

## 1. What is failing?

Grafana → **InfraPulse - Overview**: error ratio panel, request rate by route.
Which route? Since when? Did it start right after a deploy?

Logs (Grafana Explore → Loki):

```logql
{service="api"} |= " 500 "
{service="api"} |= "Traceback"
```

## 2. Is the database the cause?

```bash
ansible app -m uri -a "url=http://127.0.0.1:8000/readyz"            # 503 = API can't reach Postgres
ansible app -m shell -a "docker compose -f /opt/infrapulse/compose.yml ps db"
```

Postgres logs: `{service="db"}` in Loki.

- DB container down/restarting → see [target-down.md](target-down.md) step 2 (OOM? disk full?).
- DB up but errors persist → continue.

## 3. Was it a deploy?

Jenkins → `infrapulse-deploy-app`: when was the last deploy and which tag?
If errors started with it: **roll back first, investigate second.**

```
infrapulse-deploy-app → Build with Parameters → IMAGE_TAG = <previous good tag>
```

Check: `ansible app -m uri -a "url=http://127.0.0.1:8000/healthz return_content=true"`
shows the old tag, and the error ratio falls within ~5 minutes.

Caveat: rollback doesn't revert the database schema (ADR 0007).

## 4. Not a deploy?

- Resource pressure on the app VM → [memory.md](memory.md), [io-wait.md](io-wait.md).
- Disk full (Postgres can't write) → [disk-space.md](disk-space.md).

## Follow-up

Add a test or a check that would have caught it before deploy.
