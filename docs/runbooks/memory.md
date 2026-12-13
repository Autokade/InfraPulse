# HostLowMemory

**Fires when:** less than 10% of memory is available for 10 minutes.
**Severity:** warning. Next comes swapping, thrashing (see [io-wait.md](io-wait.md)) or OOM kills.

## 1. Who's using it?

```bash
ansible <host> -m shell -a "free -h; docker stats --no-stream --format 'table {{ '{{' }}.Name{{ '}}' }}\t{{ '{{' }}.MemUsage{{ '}}' }}'"
```

Any container at or near its limit? Any OOM kills or restarts?

```bash
ansible <host> -m shell -a "for c in \$(docker ps -aq); do docker inspect \$c --format '{{ '{{' }}.Name{{ '}}' }} OOMKilled={{ '{{' }}.State.OOMKilled{{ '}}' }} Restarts={{ '{{' }}.RestartCount{{ '}}' }}'; done"
ansible <host> -b -m shell -a "dmesg -T | grep -iE 'oom|killed process' | tail -5"
```

## 2. Context

- **App VM is 1 GB (free tier)**: API 192m + Postgres 256m + Alloy 160m + node_exporter 64m.
  Little headroom by design (ADR 0001).
- **Monitoring VM is 4 GB** (ADR 0008).
- Monitoring containers have **no swap** (`memswap_limit = mem_limit`): they fail fast with
  OOMKilled instead of thrashing. App containers may still swap.

## 3. Mitigate

- One container growing without bound → restart it (short-term), investigate (leak?).
- Everything just fits too tightly → raise a limit only if the VM has room; otherwise move the
  workload or resize (record the decision in an ADR).

## Follow-up

Container limits include page cache (ADR 0008). A "slow but not killed" container at its
limit is usually thrashing: check `vmstat` `bi` before raising anything else.
