# InfraPulse

Infrastructure as code and observability on Azure, driven by Jenkins.

## What it does (planned)

1. **Provision**: Jenkins runs Terraform (fmt, validate, tflint, Checkov, plan, cost estimate) and applies after a manual approval.
2. **Configure**: Ansible configures the VMs and deploys the app.
3. **Observe**: Prometheus, Grafana, Loki and Alertmanager, with SLOs and burn-rate alerts.
4. **Break it**: chaos experiments to show the alerts fire, with runbooks for each.

Environments are short-lived: created when needed, destroyed when not, to stay within a $100 student credit.

## Repo layout

| Folder | Purpose |
|---|---|
| `terraform/` | Bootstrap (state storage), modules, environments |
| `ansible/` | Inventory, playbooks, roles |
| `app/` | The small API being deployed and monitored |
| `observability/` | Prometheus, Alertmanager, Grafana, Loki config |
| `jenkins/` | Local Jenkins configured as code (JCasC) |
| `pipelines/` | Jenkinsfiles |
| `chaos/` | Failure-injection scripts |
| `docs/` | ADRs and runbooks |

## Status

Phase 0: scaffolding.
