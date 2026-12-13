# TargetDown

**Fires when:** Prometheus can't scrape a target for 2 minutes (`up == 0`).
**Severity:** critical.
**Labels to read first:** `job` (what is down) and `host` (where).

## Impact by job

| job | What's broken |
|---|---|
| `api` | The API is down or unreachable: users are affected |
| `node` | Host metrics are missing; the VM itself may be down |
| `prometheus`, `loki`, `alertmanager` | Part of monitoring is blind; the app may be fine |

## 1. Is the VM itself up?

```bash
az vm list -d -o table --query "[].{name:name, power:powerState}"   # 'VM running'?
ansible all -m ping                                                 # SSH reachable?
```

- VM not listed → it was destroyed (nightly cleanup at ~23:00 IST?). Recreate with
  `infrapulse-terraform-dev` (`apply`, `VMS_ENABLED=true`), then `infrapulse-deploy-app`.
- VM stopped/deallocated → `az vm start -g rg-infrapulse-dev -n <vm-name>`.
- Running but SSH times out → see "Before any runbook" (egress IPs).

## 2. Is the container running?

```bash
# job=api
ansible app -m shell -a "docker compose -f /opt/infrapulse/compose.yml ps"
# job=node
ansible <app|monitoring> -m shell -a "docker compose -f /opt/node-exporter/compose.yml ps"
# job=prometheus|loki|alertmanager
ansible monitoring -m shell -a "docker compose -f /opt/monitoring/compose.yml ps"
```

Exited or restarting? Check why before restarting:

```bash
ansible <host> -m shell -a "docker inspect <container> --format 'OOMKilled={{ '{{' }}.State.OOMKilled{{ '}}' }} Exit={{ '{{' }}.State.ExitCode{{ '}}' }}'"
```

- `OOMKilled=true` / exit 137 → it hit its memory limit: see [memory.md](memory.md).
- Otherwise read its last logs in Grafana Explore → Loki: `{container="<name>"}`.

## 3. Mitigate

- Restore the desired state (idempotent, safe to repeat):
  `ansible-playbook ansible/playbooks/site.yml` (base, exporters, monitoring, Alloy)
- API specifically: run `infrapulse-deploy-app` with the **currently deployed** tag
  (`/healthz` reports it; or the last green deploy in Jenkins).
- If the API crashes on start after a deploy → roll back: `infrapulse-deploy-app` with the
  previous tag.

## 4. Verify

Prometheus → Status → Targets: all UP. The alert resolves within ~1-2 minutes.

## Follow-up

Note the cause in the incident log / ADR if it wasn't obvious from the alert.
