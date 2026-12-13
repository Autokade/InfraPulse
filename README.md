# InfraPulse

Infrastructure as code, configuration management, observability and reliability engineering on
Azure, driven by Jenkins. Built to run entirely on an **Azure for Students** subscription: no
credit card, free-tier VMs where possible, short-lived environments.

**What it demonstrates:** Terraform modules with gated pipelines, Jenkins fully configured as code,
Ansible roles, a scanned container supply chain, secretless deploys with a managed identity,
metrics + logs + alerting as code, SLOs with burn-rate alerts that are **unit-tested**, and a chaos
experiment that **found a real design flaw**, which was fixed and verified.

![Grafana overview dashboard](docs/images/dashboard.png)

## Architecture

```mermaid
flowchart LR
  dev["Developer (WSL2)"] -->|git push| gh["GitHub: Autokade/InfraPulse"]
  subgraph local["Laptop - Docker"]
    jenkins["Jenkins<br/>JCasC + Job DSL<br/>Terraform, tflint, Checkov,<br/>Ansible, Docker CLI"]
  end
  gh -->|Jenkinsfiles + code| jenkins
  subgraph azure["Azure - indiasouthcentral"]
    subgraph shared["Foundation (owner-run Terraform)"]
      state[("Terraform state<br/>Entra-only, versioned")]
      acr[("Container registry<br/>images tagged by git SHA")]
      mi["Managed identity<br/>AcrPull only"]
    end
    subgraph rg["rg-infrapulse-dev (short-lived)"]
      app["VM app (1 GB, free tier)<br/>API + Postgres<br/>node_exporter, Alloy"]
      mon["VM monitoring (4 GB)<br/>Prometheus, Alertmanager,<br/>Grafana, Loki, Alloy"]
    end
  end
  discord["Discord #alerts"]
  jenkins -->|"plan / approve / apply"| rg
  jenkins -->|state| state
  jenkins -->|"build, Trivy, push"| acr
  jenkins -->|"Ansible over SSH"| app
  jenkins -->|"Ansible over SSH"| mon
  mi -.attached to.-> app
  app -->|"pull with managed identity"| acr
  mon -->|"scrape metrics (private network)"| app
  app -->|"logs (private network)"| mon
  mon -->|alerts| discord
```

## Delivery and infrastructure pipelines

![Jenkins Terraform pipeline](docs/images/jenkins-pipeline.png)

| Job | What it does |
|---|---|
| `infrapulse-terraform-dev` | fmt → validate → **tflint** → **Checkov** (both hard gates) → plan (archived) → **manual approval** → apply the saved plan. `VMS_ENABLED` creates or removes the VMs. |
| `infrapulse-build-app` | Build image → **Trivy** (fails on fixable HIGH/CRITICAL) → push to ACR tagged with the git SHA → optionally trigger deploy |
| `infrapulse-deploy-app` | **Unit-test alert rules** → inventory from Terraform outputs → wait for SSH → Ansible base config + monitoring → deploy app → readiness check. An older `IMAGE_TAG` is a rollback. |
| `infrapulse-cleanup-dev` | Nightly (~23:00 IST): removes VMs **without approval**, but refuses any plan that would create or replace resources |

```mermaid
flowchart LR
  tag["tag = git SHA"] --> build[docker build] --> trivy{"Trivy<br/>fixable HIGH/CRITICAL?"}
  trivy -->|yes| fail([fail])
  trivy -->|no| push[push to ACR] --> tests["promtool<br/>alert unit tests"]
  tests --> inv["inventory from<br/>Terraform outputs"] --> base["Ansible: Docker, exporters,<br/>monitoring, log shipping"]
  base --> deploy["Ansible: app<br/>managed-identity pull,<br/>compose up --wait"] --> ready{"/readyz 200?"}
  ready -->|no| fail
  ready -->|yes| ok([deployed])
```

## Observability

| Signal | Stack | Notes |
|---|---|---|
| Metrics | Prometheus + node_exporter + app `/metrics` | Scraped over the private network; API exposes RED metrics labelled by route **template** (bounded cardinality) |
| Logs | Grafana Alloy → Loki | Every container on both VMs, labelled by `host`, `service`, `container`; 72h retention |
| Dashboards | Grafana, provisioned from JSON in git | RED metrics, host health, iowait, burn rates, API logs, firing alerts |
| Alerting | Prometheus rules → Alertmanager → **Discord** | Rules validated by `promtool`/`amtool` and **unit-tested** before every deploy |

Grafana, Prometheus and Alertmanager listen on `127.0.0.1` only; access is via `scripts/tunnel.sh`.

## SLOs and alerting

| SLO | Target | Error budget |
|---|---|---|
| Availability | 99% of API requests succeed (non-5xx) | 1% |
| Latency | 95% of **successful** requests complete within 250 ms | 5% |

Alerts use **multi-window, multi-burn-rate** rules (Google SRE Workbook): page at 14.4x burn
(budget gone in ~2 days) over 1h **and** 5m; warn at 6x (~5 days) over 6h **and** 30m. The long
window proves significance; the short one makes alerts clear soon after a fix.

![Prometheus alert rules](docs/images/prometheus-alerts.png)

**Alert rules have unit tests** (`promtool test rules`): synthetic metric histories with expected
firing times, e.g. "healthy for 60 min, then 50% errors: nothing at minute 55, page at minute 80",
and "slow *failed* requests must not fire the latency alert". They run in the deploy pipeline.

Every alert links to a **runbook** in [`docs/runbooks/`](docs/runbooks/).

![Discord alert notifications](docs/images/discord-alert.png)

## Chaos engineering: the database outage experiment

Hypothesis: *stop the database under load, and the SLO burn-rate alerts fire within ~5 minutes.*

**Run 1 - the hypothesis failed.** Requests waited 30 s for a DB connection and exhausted the API's
worker threads. `/metrics` shared those threads, so **Prometheus couldn't scrape the API and the SLO
alerts had no data**: they went blind exactly when the service broke. A generic `TargetDown` alert
happened to cover the gap.

**Fix** (shipped through the normal pipeline): fail fast (2 s pool timeout, clean 503), and serve
`/metrics` and `/healthz` from the event loop so monitoring never competes with user requests.

**Run 2 - passed.** `ApiErrorBudgetFastBurn` fired **during** the outage, `TargetDown` stayed quiet,
recovery took 4 s instead of 40 s, and the alert cleared ~5.7 min after recovery. A follow-up change
made the latency SLO count only successful requests, so one outage no longer pages twice.

Details: [`chaos/README.md`](chaos/README.md), [ADR 0011](docs/adr/0011-chaos-experiment-db-outage.md).

## Security decisions

- **No long-lived secrets in the repo, images or VMs' configs.** Azure credentials, SSH key, Grafana
  password and Discord webhook live in `~/.infrapulse/secrets/`, reach Jenkins as Docker secrets
  loaded by JCasC, and reach VMs only as root/service-owned files.
- **No registry passwords:** admin user disabled; Jenkins pushes with its service principal; the
  app VM pulls with a **managed identity** limited to `AcrPull`.
- Terraform state: shared keys **disabled**, Entra ID only, versioning + soft delete.
- **Gates:** Checkov, tflint, Trivy and alert unit tests are hard gates; every accepted risk is
  skipped **in code with a reason** ([ADR 0003](docs/adr/0003-checkov-findings.md), [ADR 0005](docs/adr/0005-container-registry.md)).
- Nothing but SSH is open to the internet, and only from the admin network's egress IPs.
- Containers run as non-root; build tools are pinned and pulled from registries, not live downloads.

## Cost controls

Running cost stays near **$0** on a $100 student credit, with no card on the subscription:

- App VM on the free tier (B2ats_v2); monitoring VM B2als_v2 at ~$0.025/h ([ADR 0008](docs/adr/0008-monitoring-memory-and-vm-size.md)).
- VMs exist only while working (`VMS_ENABLED`); network, registry and identity are free or nearly free.
- Nightly cleanup job as a safety net, defined in JCasC so restarts can't erase its schedule.

## Trade-offs and limitations

- **Jenkins and Alloy use the Docker socket**: root-equivalent on their hosts. Accepted for a
  single-user laptop and dev VMs; a shared setup would use rootless builders and dedicated agents.
- **Builds run on the Jenkins controller.** A real setup would use separate agents.
- **Service principal has Contributor on the subscription** (planned: scope to resource groups).
- **The database lives only as long as the VM**, and rollback doesn't revert schema changes.
- **3-day Prometheus retention**: burn-rate alerting works, but 30-day SLO compliance can't be reported.
- **Nightly cleanup only runs if the laptop is on**; a cloud-side scheduler would close the gap.
- **No webhooks:** GitHub can't reach Jenkins inside WSL, so builds are started manually or by cron.
- **`indiasouthcentral` is a newer region:** some services and public price data are missing.

## Repo layout

| Path | Purpose |
|---|---|
| `terraform/bootstrap/` | Foundation (owner-run): state storage, registry, managed identity, role assignments |
| `terraform/modules/` | `network` (VNet, NSG), `vm` (Ubuntu VM, cloud-init swap, optional identity) |
| `terraform/envs/dev/` | Dev environment: remote state, `vms_enabled` switch |
| `ansible/roles/` | `docker`, `node_exporter`, `app`, `monitoring` (Prometheus, Grafana, Loki, Alertmanager), `alloy` |
| `ansible/roles/monitoring/files/prometheus/` | Alert rules, SLO rules, and their unit tests |
| `app/` | FastAPI + Postgres demo API: `/healthz`, `/readyz`, `/metrics` |
| `jenkins/` | Jenkins image, JCasC (jobs, parameters, schedules, credentials), compose file |
| `pipelines/` | Jenkinsfiles |
| `chaos/` | Load generator and chaos experiments with automatic recovery |
| `scripts/` | Session setup, inventory generation, egress-IP detection, SSH tunnel |
| `docs/adr/` | Architecture decision records |
| `docs/runbooks/` | One runbook per alert |

## Running it yourself

<details>
<summary>Setup outline</summary>

1. `az login`; register `Microsoft.Storage`, `Compute`, `Network`, `ContainerRegistry`, `ManagedIdentity`.
2. Create the Jenkins service principal; write secrets to `~/.infrapulse/secrets/`
   (Azure credentials, Jenkins and Grafana passwords, Discord webhook, ACR login server) and
   generate `~/.ssh/infrapulse_ed25519`.
3. `terraform/bootstrap`: `terraform apply` (state, registry, identity); write `backend.hcl`.
4. `jenkins/`: copy `.env.example` to `.env`, then `docker compose up -d --build`.
5. Jenkins: `infrapulse-terraform-dev` (apply, VMs on) → `infrapulse-build-app` (deploy on).
6. `source scripts/env.sh && ./scripts/tunnel.sh` → Grafana on http://localhost:3000.

</details>

## Roadmap

- [x] **Phase 1** - Terraform modules, remote state, Jenkins as code, gated pipeline, nightly cleanup
- [x] **Phase 2** - Ansible roles, demo API, registry, build-scan-push, managed-identity deploys, rollback by tag
- [x] **Phase 3** - Prometheus, Grafana, Loki + Alloy, Alertmanager with validated rules
- [x] **Phase 4** - Runbooks, SLOs with burn-rate alerts, alert unit tests, chaos experiment, Discord notifications

Possible next steps: Tailscale instead of public SSH, scoped service principal, cloud-side cleanup
schedule, longer metrics retention for 30-day SLO reporting, more chaos experiments.

## Decision records

| ADR | Decision |
|---|---|
| [0001](docs/adr/0001-region-and-vm-sizing.md) | Region and VM sizing on the free tier |
| [0002](docs/adr/0002-no-devtestlab-auto-shutdown.md) | No DevTestLab auto-shutdown in this region |
| [0003](docs/adr/0003-checkov-findings.md) | Checkov findings: fixes and accepted risks |
| [0004](docs/adr/0004-multi-egress-admin-ips.md) | Admin network with several egress IPs |
| [0005](docs/adr/0005-container-registry.md) | Container registry in the foundation layer |
| [0006](docs/adr/0006-image-build-pipeline.md) | Image build pipeline: Docker socket, Trivy gate, pinned tools |
| [0007](docs/adr/0007-deploy-with-managed-identity.md) | Deploys with a managed identity; rollback by tag |
| [0008](docs/adr/0008-monitoring-memory-and-vm-size.md) | Monitoring memory: page-cache thrashing and VM size |
| [0009](docs/adr/0009-logs-alerting-and-session-lessons.md) | Logs, alerting, and lessons (JCasC erasing triggers and parameters) |
| [0010](docs/adr/0010-slos-and-burn-rate-alerts.md) | SLOs with burn-rate alerts, unit-tested |
| [0011](docs/adr/0011-chaos-experiment-db-outage.md) | Chaos experiment: database outage blinded the SLO alerts |
