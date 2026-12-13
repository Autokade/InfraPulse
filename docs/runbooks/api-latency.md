# ApiLatencyBudgetFastBurn / ApiLatencyBudgetSlowBurn

**SLO:** 95% of API requests complete within 250 ms over 30 days; budget 5% (ADR 0010).
**Fast burn (critical):** budget would be gone in ~2 days. **Slow burn (warning):** ~5 days.
Slow, not broken.

## 1. Which routes?

Grafana → **API latency p95 by route**. One route slow → likely its query.
All routes slow → likely the host or the database.

## 2. Is the app VM short on resources?

```bash
ansible app -m shell -a "vmstat 2 5"                                # 'wa' high = disk; 'si/so' high = swapping
ansible app -m shell -a "docker stats --no-stream; free -h"
```

B-series VMs run on CPU credits. When they're exhausted the VM is throttled:

```bash
az monitor metrics list \
  --resource $(az vm show -g rg-infrapulse-dev -n vm-infrapulse-dev-app --query id -o tsv) \
  --metric "CPU Credits Remaining" --interval PT5M --offset 2h -o table
```

- Credits near 0 → expected under sustained load on B-series; reduce load or accept.
- High iowait → [io-wait.md](io-wait.md). Low memory → [memory.md](memory.md).

## 3. Is the database slow?

`{service="db"}` in Loki: long checkpoints, lock waits, errors.

## 4. Mitigate

- Recent deploy and only new routes are slow → roll back (see [api-errors.md](api-errors.md) step 3).
- Load test or chaos experiment running? Stop it.

## Follow-up

If it's real load, size or caching changes go in an ADR.
