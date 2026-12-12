# ADR 0001: Region and VM sizing

Date: 2026-12-13
Status: Accepted

## Context

- Subscription: Azure for Students. No credit card; $100 credit for 12 months; subscription is disabled (not billed) when credit runs out.
- Region policy allows a fixed set of regions; `indiasouthcentral` is allowed.
- Quota in `indiasouthcentral`: 6 total regional vCPUs; Basv2 family 10.
- Free tier (12 months): 750 hours/month per size of B1s, B2ats_v2, B2pts_v2 Linux VMs; 2x P6 64 GB managed disks; 1 Standard container registry.
- B2pts_v2 (ARM) is not offered to this subscription in `indiasouthcentral`.
- `indiasouthcentral` is not yet in the public Retail Prices API; Central India lists B2als_v2 Linux at $0.0246/hour.

## Decision

- Region: `indiasouthcentral`.
- Two VMs, both Standard_B2ats_v2 (2 vCPU, 1 GB): `app` and `monitoring`. Uses 4 of 6 vCPUs.
- OS disks: Premium SSD P6 (64 GB) to stay inside the free disk allowance.
- Environments are short-lived: created per work session, destroyed afterwards, plus a nightly cleanup job.

## Consequences

- VM and disk cost stays at $0 while combined VM hours stay under 750/month (about 12 hours/day for two VMs).
- Public IPs and egress come from the credit (cents per session).
- 1 GB RAM per VM requires a swap file, container memory limits, short retention, and no Tempo/tracing for now.
- Fallback if monitoring runs out of memory: move only `monitoring` to B2als_v2 (4 GB), paid from credit.
- B-series VMs are burstable: sustained 100% CPU (e.g. chaos tests) uses up CPU credits and the VM slows down.
