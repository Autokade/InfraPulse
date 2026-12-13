# HostLowDiskSpace

**Fires when:** less than 15% of `/` is free for 10 minutes.
**Severity:** warning. At 0%, Postgres, Prometheus and Loki stop writing.

## 1. What's using the space?

```bash
ansible <host> -m shell -a "df -h /"
ansible <host> -b -m shell -a "du -xh --max-depth=2 / 2>/dev/null | sort -rh | head -15"
ansible <host> -m shell -a "docker system df"
```

## 2. Usual suspects and safe fixes

| Suspect | Check | Fix |
|---|---|---|
| Old Docker images | `docker system df` (Images, RECLAIMABLE) | `docker image prune -a -f` (keeps images in use) |
| Container logs | `/var/lib/docker/containers` | Log rotation is set (10m x 3 per container, roles/docker); if bypassed, recreate the container |
| systemd journal | `journalctl --disk-usage` | `sudo journalctl --vacuum-size=200M` |
| Prometheus data | `prometheus_data` volume | Retention is 3d / 1GB; lower in roles/monitoring defaults if needed |
| Loki data | `loki_data` volume | Retention 72h (compactor); check the compactor runs: `{service="loki"} |= "compactor"` |
| Postgres | `dbdata` volume | Real data growth: needs a bigger disk (P10 is not free) |

**Never** `docker volume prune` on these VMs: it deletes the database and monitoring data.

## 3. Verify

`df -h /` back above 15%; the alert resolves after ~10 minutes.

## Follow-up

If growth is legitimate, decide on disk size or retention in an ADR.
