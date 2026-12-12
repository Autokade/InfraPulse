# ADR 0005: Container registry in the foundation layer

Date: 2026-12-13
Status: Accepted

## Context

The app needs a private registry. Jenkins' service principal is Contributor, which can
create resources but cannot create role assignments. The registry needs role assignments
(push for Jenkins, pull for VMs) and should survive dev VM teardowns.

## Decision

- Azure Container Registry, Standard tier (free for 12 months on Azure for Students),
  in `terraform/bootstrap` (run by the subscription owner), resource group `rg-infrapulse-shared`.
- `admin_enabled = false`: no shared username/password; only Entra identities with roles.
- AcrPush for the Jenkins service principal and the admin user, managed in Terraform.
- Images are scanned by Trivy in the pipeline instead of paid Defender scanning.
- Checkov skips: CKV_AZURE_139 (public endpoint; private endpoints need Premium),
  CKV_AZURE_163 (Defender is paid; Trivy instead), and CKV_AZURE_164/165/166/167/233/237
  (Premium-only features).

## Consequences

- bootstrap is now the "foundation" layer: run manually by the owner, not by Jenkins.
- Registry is reachable from the internet; protected by Entra auth only.
- Free tier ends after 12 months; Basic tier is the cheapest fallback.
