# InfraPulse

Infrastructure as code and observability on Azure, driven by Jenkins.
Built to run entirely on an **Azure for Students** subscription: no credit card, free-tier VMs,
short-lived environments.

> **Status:** Phase 1 (Terraform + Jenkins) complete. Phases 2-4 in progress; see [Roadmap](#roadmap).

## Architecture

```mermaid
flowchart LR
  dev["Developer (WSL2)"] -->|git push| gh["GitHub: Autokade/InfraPulse"]
  subgraph local["Laptop - Docker"]
    jenkins["Jenkins<br/>JCasC + Job DSL<br/>Terraform, tflint, Checkov"]
  end
  gh -->|Jenkinsfile + code| jenkins
  subgraph azure["Azure - indiasouthcentral"]
    state[("Storage account<br/>Terraform state<br/>Entra-only, versioned")]
    subgraph rg["rg-infrapulse-dev"]
      nsg["NSG: SSH from admin IP only"]
      app["VM app<br/>B2ats_v2, 1 GB + 2 GB swap"]
      mon["VM monitoring<br/>B2ats_v2, 1 GB + 2 GB swap"]
    end
  end
  jenkins -->|"service principal: plan / apply"| rg
  jenkins -->|"state lock + read/write"| state
```

## Pipelines

### `infrapulse-terraform-dev` (manual)

```mermaid
flowchart LR
  fmt[fmt -check] --> init[init + validate] --> lint["tflint (hard gate)"] --> scan["Checkov (hard gate)"]
  scan --> ip[detect admin IP] --> plan["plan (saved, archived as plan.txt)"]
  plan -->|"ACTION=apply and changes"| approve{{manual approval}} --> apply[apply saved plan]
  plan -->|"ACTION=plan or no changes"| done([done])
```

| Parameter | Meaning |
|---|---|
| `ACTION=plan` | Preview only, never changes anything |
| `ACTION=apply` | Plan, pause for a human to review `plan.txt` and approve, then apply exactly that plan |
| `VMS_ENABLED` | `true` = VMs should exist, `false` = remove VMs (the free network stays) |

### `infrapulse-cleanup-dev` (nightly, ~23:00 IST)

Plans `VMS_ENABLED=false` and applies **without approval**, but first inspects the plan JSON
and **refuses to apply anything that creates or replaces resources**. It can only delete.

## Repo layout

| Path | Purpose |
|---|---|
| `terraform/bootstrap/` | One-time config that creates the state storage account (local state) |
| `terraform/modules/network/` | Resource group, VNet, subnet, NSG with admin-only SSH |
| `terraform/modules/vm/` | Ubuntu 24.04 VM, static public IP, P6 disk, cloud-init swap |
| `terraform/envs/dev/` | Dev environment: calls the modules, remote state, `vms_enabled` switch |
| `jenkins/` | Jenkins image (toolchain + plugins), JCasC config, compose file |
| `pipelines/` | Jenkinsfiles |
| `docs/adr/` | Architecture decision records |
| `ansible/`, `app/`, `observability/`, `chaos/` | Phases 2-4 |

## Running it yourself

<details>
<summary>Prerequisites</summary>

- Linux or WSL2 with Docker and Docker Compose v2
- Azure CLI, Terraform >= 1.9, jq
- An Azure subscription (built and tested on Azure for Students)

</details>

<details>
<summary>1. Log in and register Azure services</summary>

```bash
az login   # under WSL: BROWSER=echo az login, then open the printed URL yourself
for NS in Microsoft.Storage Microsoft.Compute Microsoft.Network; do az provider register --namespace $NS; done
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
```

</details>

<details>
<summary>2. Bootstrap remote state</summary>

```bash
cd terraform/bootstrap
terraform init && terraform apply
terraform output -raw backend_config > ../envs/dev/backend.hcl
```

</details>

<details>
<summary>3. Service principal and secrets for Jenkins</summary>

```bash
SP=$(az ad sp create-for-rbac --name sp-infrapulse-jenkins --role Contributor \
     --scopes /subscriptions/$ARM_SUBSCRIPTION_ID -o json)
az role assignment create --assignee $(echo "$SP" | jq -r .appId) \
   --role "Storage Blob Data Contributor" --scope <state-storage-account-id>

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
<summary>4. Start Jenkins</summary>

```bash
cd jenkins
cp .env.example .env   # set TERRAFORM_VERSION to match your local terraform
docker compose up -d --build
# http://localhost:8081 - user: admin, password: ~/.infrapulse/secrets/jenkins_admin_password
```

</details>

## Cost controls

Running cost stays near **$0** ([ADR 0001](docs/adr/0001-region-and-vm-sizing.md)):

- **Free tier:** 750 h/month of `B2ats_v2` shared by both VMs; 2x P6 64 GB disks.
- **Short-lived environments:** VMs only exist while working (`VMS_ENABLED`); the network is free and stays.
- **Nightly cleanup job** as a safety net (DevTestLab auto-shutdown isn't available in this region, [ADR 0002](docs/adr/0002-no-devtestlab-auto-shutdown.md)).
- **No card on the subscription:** if credit ran out, Azure disables the subscription instead of billing.

## Security decisions

- Terraform state: **shared keys disabled**, Entra ID only, versioning + 7-day soft delete.
- Jenkins secrets are **files** (Docker Compose secrets, outside the repo) loaded by JCasC, never environment variables.
- Azure credentials are Jenkins `credentials()` bindings, masked in logs.
- SSH: key-only, allowed only from the current admin IP (auto-detected by the pipeline).
- Checkov and tflint are hard gates; every accepted risk is skipped **in code with a reason**
  ([ADR 0003](docs/adr/0003-checkov-findings.md)).

## Trade-offs and limitations

- **Builds run on the Jenkins controller** (2 executors). Fine for a single-user local setup; a real setup would use separate agents.
- **Service principal has Contributor on the subscription.** Broader than needed; scoping it to resource groups is planned.
- **The nightly cleanup only runs if the laptop is on.** A cloud-side scheduler (e.g. GitHub Actions on a schedule) would close this gap.
- **Dynamic home IP** means the SSH rule goes stale; each pipeline run updates it.
- **1 GB RAM VMs** need swap, memory limits and short retention for the monitoring stack.
- **No webhooks:** GitHub can't reach Jenkins inside WSL, so builds are started manually or by cron.
- **`indiasouthcentral` is a newer region:** some services (DevTestLab schedules) and public price data are missing.

## Roadmap

- [x] **Phase 1** - Terraform modules, remote state, Jenkins as code, gated pipeline, nightly cleanup
- [ ] **Phase 2** - Ansible: inventory from Terraform outputs, Docker role, deploy a small API + Postgres
- [ ] **Phase 3** - Observability: Prometheus, Grafana, Loki, Alertmanager on a 1 GB VM
- [ ] **Phase 4** - SLOs with burn-rate alerts, chaos experiments, runbooks

## Decision records

- [0001 - Region and VM sizing](docs/adr/0001-region-and-vm-sizing.md)
- [0002 - No DevTestLab auto-shutdown](docs/adr/0002-no-devtestlab-auto-shutdown.md)
- [0003 - Checkov findings](docs/adr/0003-checkov-findings.md)
