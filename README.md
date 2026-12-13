# InfraPulse

Infrastructure as code, configuration management and observability on Azure, driven by Jenkins.
Built to run entirely on an **Azure for Students** subscription: no credit card, free-tier VMs,
short-lived environments.

> **Status:** Phases 1-3 (Terraform + Jenkins, Ansible + delivery, observability) complete.
> Phase 4 in progress; see [Roadmap](#roadmap).

## Architecture

```mermaid
flowchart LR
  dev["Developer (WSL2)"] -->|git push| gh["GitHub: Autokade/InfraPulse"]
  subgraph local["Laptop - Docker"]
    jenkins["Jenkins<br/>JCasC + Job DSL<br/>Terraform, tflint, Checkov,<br/>Ansible, Docker CLI"]
  end
  gh -->|Jenkinsfiles + code| jenkins
  subgraph azure["Azure - indiasouthcentral"]
    subgraph shared["rg-infrapulse-shared / tfstate (foundation)"]
      state[("Terraform state<br/>Entra-only, versioned")]
      acr[("Container registry<br/>images tagged by git SHA")]
      mi["Managed identity<br/>AcrPull only"]
    end
    subgraph rg["rg-infrapulse-dev (short-lived)"]
      nsg["NSG: SSH from admin IPs only"]
      app["VM app<br/>API + Postgres (Compose)"]
      mon["VM monitoring<br/>(Phase 3)"]
    end
  end
  jenkins -->|"plan / apply"| rg
  jenkins -->|"state"| state
  jenkins -->|"build, Trivy, push"| acr
  jenkins -->|"Ansible over SSH"| app
  mi -.attached to.-> app
  app -->|"pull with managed identity"| acr
```

## Pipelines

### Delivery: `infrapulse-build-app` → `infrapulse-deploy-app`

```mermaid
flowchart LR
  tag["tag = git SHA"] --> build[docker build] --> trivy{"Trivy<br/>fixable HIGH/CRITICAL?"}
  trivy -->|yes| fail([fail])
  trivy -->|no| push[push to ACR] --> trigger["trigger deploy<br/>(if DEPLOY)"]
  trigger --> inv["inventory from<br/>Terraform outputs"] --> ssh[wait for SSH] --> base["Ansible: Docker role"]
  base --> deploy["Ansible: app role<br/>managed-identity pull,<br/>compose up --wait"] --> ready{"/readyz 200?"}
  ready -->|no| fail
  ready -->|yes| ok([deployed])
```

- **Rollback:** run `infrapulse-deploy-app` with an older `IMAGE_TAG`. `/healthz` reports the running tag.
- The API port is **not** public: it's reached over SSH/Ansible and, in Phase 3, over the private network.

### Infrastructure: `infrapulse-terraform-dev` (manual)

```mermaid
flowchart LR
  fmt[fmt -check] --> init[init + validate] --> lint["tflint (hard gate)"] --> scan["Checkov (hard gate)"]
  scan --> ip[detect admin IPs] --> plan["plan (saved, archived as plan.txt)"]
  plan -->|"ACTION=apply and changes"| approve{{manual approval}} --> apply[apply saved plan]
  plan -->|"ACTION=plan or no changes"| done([done])
```

| Parameter | Meaning |
|---|---|
| `ACTION=plan` | Preview only, never changes anything |
| `ACTION=apply` | Plan, pause for a human to review `plan.txt` and approve, then apply exactly that plan |
| `VMS_ENABLED` | `true` = VMs should exist, `false` = remove VMs (the free network stays) |

### Safety net: `infrapulse-cleanup-dev` (nightly, ~23:00 IST)

Plans `VMS_ENABLED=false` and applies **without approval**, but first inspects the plan JSON
and **refuses to apply anything that creates or replaces resources**. It can only delete.

## Repo layout

| Path | Purpose |
|---|---|
| `terraform/bootstrap/` | Foundation (owner-run): state storage, container registry, app managed identity, role assignments |
| `terraform/modules/network/` | Resource group, VNet, subnet, NSG with admin-only SSH |
| `terraform/modules/vm/` | Ubuntu 24.04 VM, static public IP, P6 disk, cloud-init swap, optional managed identity |
| `terraform/envs/dev/` | Dev environment: calls the modules, remote state, `vms_enabled` switch |
| `ansible/` | Config, roles (`docker`, `app`), playbooks (`site.yml`, `deploy-app.yml`) |
| `app/` | Demo API: FastAPI + Postgres, `/healthz`, `/readyz`, Prometheus `/metrics` |
| `jenkins/` | Jenkins image (toolchain + plugins), JCasC config, compose file |
| `pipelines/` | Jenkinsfiles |
| `scripts/` | `env.sh` (session setup), `gen-inventory.sh`, `detect-admin-cidrs.sh` |
| `docs/adr/` | Architecture decision records |
| `observability/`, `chaos/` | Phases 3-4 |

## Running it yourself

<details>
<summary>Prerequisites</summary>

- Linux or WSL2 with Docker and Docker Compose v2
- Azure CLI, Terraform >= 1.9, jq, Python 3 with venv
- An Azure subscription (built and tested on Azure for Students)

</details>

<details>
<summary>1. Log in and register Azure services</summary>

```bash
az login   # under WSL: BROWSER=echo az login, then open the printed URL yourself
for NS in Microsoft.Storage Microsoft.Compute Microsoft.Network Microsoft.ContainerRegistry Microsoft.ManagedIdentity; do
  az provider register --namespace $NS
done
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
```

</details>

<details>
<summary>2. Service principal for Jenkins</summary>

```bash
SP=$(az ad sp create-for-rbac --name sp-infrapulse-jenkins --role Contributor \
     --scopes /subscriptions/$ARM_SUBSCRIPTION_ID -o json)

mkdir -p ~/.infrapulse/secrets && cd ~/.infrapulse/secrets
echo "$SP" | jq -j .appId > arm_client_id
echo "$SP" | jq -j .password > arm_client_secret
echo "$SP" | jq -j .tenant > arm_tenant_id
printf '%s' "$ARM_SUBSCRIPTION_ID" > arm_subscription_id
openssl rand -base64 18 | tr -d '\n' > jenkins_admin_password
chmod 600 *
ssh-keygen -t ed25519 -f ~/.ssh/infrapulse_ed25519 -N ""
```

</details>

<details>
<summary>3. Foundation (state, registry, identity)</summary>

```bash
export TF_VAR_jenkins_sp_object_id=$(az ad sp list --display-name sp-infrapulse-jenkins --query "[0].id" -o tsv)
cd terraform/bootstrap
terraform init && terraform apply
terraform output -raw backend_config > ../envs/dev/backend.hcl
az role assignment create --assignee <jenkins-sp-app-id> \
   --role "Storage Blob Data Contributor" --scope <state-storage-account-id>
printf '%s' "$(terraform output -raw acr_login_server)" > ~/.infrapulse/secrets/acr_login_server
```

</details>

<details>
<summary>4. Start Jenkins</summary>

```bash
cd jenkins
cp .env.example .env   # TERRAFORM_VERSION and ANSIBLE_CORE_VERSION to match your local tools;
                       # DOCKER_GID=$(stat -c %g /var/run/docker.sock)
docker compose up -d --build
# http://localhost:8081 - user: admin, password: ~/.infrapulse/secrets/jenkins_admin_password
```

</details>

<details>
<summary>5. Create VMs, build and deploy</summary>

1. `infrapulse-terraform-dev`: `ACTION=apply`, `VMS_ENABLED=true`, review `plan.txt`, approve.
2. `infrapulse-build-app`: `DEPLOY=true`. Builds, scans, pushes, then triggers the deploy.
3. Check: `source scripts/env.sh && ./scripts/gen-inventory.sh && ansible app -m uri -a "url=http://127.0.0.1:8000/healthz return_content=true"`

</details>

## Cost controls

Running cost stays near **$0** ([ADR 0001](docs/adr/0001-region-and-vm-sizing.md)):

- **Free tier:** 750 h/month of `B2ats_v2` shared by both VMs; 2x P6 64 GB disks; Standard container registry (12 months).
- **Short-lived environments:** VMs only exist while working (`VMS_ENABLED`); the network is free and stays.
- **Nightly cleanup job** as a safety net (DevTestLab auto-shutdown isn't available in this region, [ADR 0002](docs/adr/0002-no-devtestlab-auto-shutdown.md)).
- **No card on the subscription:** if credit ran out, Azure disables the subscription instead of billing.

## Security decisions

- Terraform state: **shared keys disabled**, Entra ID only, versioning + 7-day soft delete.
- **No registry passwords anywhere:** admin user disabled; Jenkins pushes with its service principal,
  the app VM pulls with a **managed identity** limited to `AcrPull` ([ADR 0007](docs/adr/0007-deploy-with-managed-identity.md)).
- **Trivy gate:** images with fixable HIGH/CRITICAL vulnerabilities are never pushed ([ADR 0006](docs/adr/0006-image-build-pipeline.md)).
- Images run as a non-root user; API port not exposed to the internet.
- Jenkins secrets (Azure credentials, SSH key, admin password) are **files** (Docker Compose secrets,
  outside the repo) loaded by JCasC, never environment variables; Azure credentials are masked in logs.
- SSH: key-only, allowed only from the admin network's egress IPs ([ADR 0004](docs/adr/0004-multi-egress-admin-ips.md)).
- Checkov and tflint are hard gates; every accepted risk is skipped **in code with a reason**
  ([ADR 0003](docs/adr/0003-checkov-findings.md), [ADR 0005](docs/adr/0005-container-registry.md)).
- Build tools are pinned and pulled from container registries, not live downloads.

## Trade-offs and limitations

- **Jenkins uses the host Docker socket** to build images: root-equivalent on the host. Accepted for a
  single-user laptop; a shared setup would use rootless BuildKit or dedicated agents.
- **Builds run on the Jenkins controller** (2 executors). A real setup would use separate agents.
- **Service principal has Contributor on the subscription.** Broader than needed; scoping it to resource groups is planned.
- **The database lives only as long as the VM**, and **rollback doesn't roll back the schema**:
  schema changes must stay backward-compatible.
- **Every commit produces a new image tag**, even when `app/` didn't change.
- **The nightly cleanup only runs if the laptop is on.** A cloud-side scheduler would close this gap.
- **Multi-WAN admin network:** the SSH rule allows every detected egress IP; detection is sampled, so a rare IP can be missed.
- **1 GB RAM VMs** need swap, memory limits and short retention for the monitoring stack.
- **No webhooks:** GitHub can't reach Jenkins inside WSL, so builds are started manually or by cron.
- **`indiasouthcentral` is a newer region:** some services (DevTestLab schedules) and public price data are missing.

## Roadmap

- [x] **Phase 1** - Terraform modules, remote state, Jenkins as code, gated pipeline, nightly cleanup
- [x] **Phase 2** - Ansible roles, demo API, registry, build-scan-push, managed-identity deploys, rollback by tag
- [x] **Phase 3** - Observability: Prometheus, Grafana, Loki + Alloy, Alertmanager with promtool-validated rules
- [ ] **Phase 4** - SLOs with burn-rate alerts, chaos experiments, runbooks

## Decision records

- [0001 - Region and VM sizing](docs/adr/0001-region-and-vm-sizing.md)
- [0002 - No DevTestLab auto-shutdown](docs/adr/0002-no-devtestlab-auto-shutdown.md)
- [0003 - Checkov findings](docs/adr/0003-checkov-findings.md)
- [0004 - Multi-egress admin IPs](docs/adr/0004-multi-egress-admin-ips.md)
- [0005 - Container registry](docs/adr/0005-container-registry.md)
- [0006 - Image build pipeline](docs/adr/0006-image-build-pipeline.md)
- [0007 - Deploying with a managed identity](docs/adr/0007-deploy-with-managed-identity.md)
- [0008 - Monitoring memory and VM size](docs/adr/0008-monitoring-memory-and-vm-size.md)
- [0009 - Logs, alerting, and lessons](docs/adr/0009-logs-alerting-and-session-lessons.md)
