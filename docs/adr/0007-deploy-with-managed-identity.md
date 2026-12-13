# ADR 0007: Deploying the app - managed identity, Ansible, rollback by tag

Date: 2026-12-13
Status: Accepted

## Context

The app VM must pull private images from ACR. Jenkins' service principal has Contributor
on the subscription, so its secret must never be placed on a VM. Jenkins also cannot
create role assignments, and dev VMs are destroyed and recreated often.

## Decisions

1. **User-assigned managed identity for registry pulls.**
   - `id-infrapulse-app` is created in the foundation layer (`terraform/bootstrap`) with
     `AcrPull` on the registry only. Dev VMs just attach it (Contributor may do that).
   - On the VM, Ansible asks the instance metadata endpoint (169.254.169.254) for an Entra
     token, exchanges it at `https://<acr>/oauth2/exchange` for a short-lived registry token,
     logs Docker in, pulls, and logs out. No stored secret exists anywhere.
   - A system-assigned identity was rejected: it is recreated with every VM, and each new
     one would need a role assignment Jenkins cannot create.

2. **Ansible deploys a Compose stack** (`roles/app`): Postgres + API, memory-limited for a
   1 GB VM, `up -d --wait`, then a `/readyz` check. A broken image fails the deploy.

3. **Port 8000 is not exposed to the internet.** The NSG only allows SSH from admin IPs;
   the API is reached through SSH/Ansible now, and over the private network by the
   monitoring VM in Phase 3.

4. **Images are tagged with the repo's git SHA; rollback = deploy an older tag.**
   `/healthz` reports the running tag (`APP_VERSION`).

5. **Jenkins:** `infrapulse-build-app` (build, Trivy, push) triggers `infrapulse-deploy-app`
   (inventory from Terraform, wait for SSH, base config, deploy). The deploy job can be run
   by hand with any tag. The SSH private key is a Jenkins credential loaded by JCasC from a
   Docker secret file.

## Consequences and limitations

- **The database lives only as long as the VM.** Destroying VMs loses data. A durable option
  is Azure Database for PostgreSQL (has a 12-month free tier) or a separate managed disk.
- **Rollback does not roll back the database.** If a release changed the schema, older code
  may break; schema changes must be backward-compatible (expand, then contract).
- **Any commit creates a new image tag**, even one that doesn't touch `app/`. Simple and
  traceable, but wasteful; a later refinement is building only when `app/` changes.
- The DB password is generated on the VM on first deploy and never leaves it.

## Lessons from making the deploy run in Jenkins

Running the same steps from a fresh clone exposed laptop-only assumptions, each now fixed:
the executable bit (git on `/mnt/d` doesn't record it: use `git update-index --chmod=+x`),
a missing `~/.ssh` in the Jenkins home, and an empty `ansible/inventory/` folder that git
doesn't track. Testing from a fresh clone before pushing catches these cheaply.
