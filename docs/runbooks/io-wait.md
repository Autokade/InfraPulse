# HostHighIOWait

**Fires when:** over 50% of CPU time is iowait for 10 minutes.
**Severity:** warning. The host is waiting on disk; everything on it slows down.
This alert exists because of the Grafana incident in ADR 0008.

## 1. Reads, writes, or swap?

```bash
ansible <host> -m shell -a "vmstat 2 5"
ansible <host> -m shell -a "cat /proc/pressure/io /proc/pressure/memory"
```

| vmstat shows | Meaning |
|---|---|
| `bi` high, `si/so` ~0 | **Page-cache thrashing**: a container at its memory limit keeps re-reading its own files (ADR 0008) |
| `si/so` high | The VM is swapping: total memory pressure, see [memory.md](memory.md) |
| `bo` high | Heavy writes: database checkpoints, Prometheus compaction, log bursts |

## 2. Which container?

```bash
ansible <host> -m shell -a "docker stats --no-stream --format 'table {{ '{{' }}.Name{{ '}}' }}\t{{ '{{' }}.MemUsage{{ '}}' }}\t{{ '{{' }}.BlockIO{{ '}}' }}'"
```

A container near its `mem_limit` with large, growing BlockIO reads is the usual culprit.

## 3. Mitigate

- Thrashing container → raise its `mem_limit` in the role's compose template (if the VM has
  room) and redeploy with `ansible-playbook ansible/playbooks/site.yml`.
- VM out of memory overall → [memory.md](memory.md).
- Context: the P6 disk guarantees only ~240 IOPS; sustained heavy I/O will always hurt.

## 4. Verify

`vmstat`: `wa` back near 0. Dashboard: **CPU waiting on disk (iowait)** panel drops.

## Follow-up

Record the measured numbers (bi, wa, limits) in an ADR, as in ADR 0008.
