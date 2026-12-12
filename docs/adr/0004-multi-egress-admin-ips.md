# ADR 0004: Allow every egress IP of the admin network

Date: 2026-12-13
Status: Accepted

## Context

SSH to the VMs timed out at random, on both VMs. Raw TCP tests showed intermittent
failures from the laptop. Repeated "what's my IP" lookups returned three different
public IPs (multi-WAN / carrier NAT): connections leaving through any IP other than
the single allowed /32 were silently dropped by the NSG.

## Decision

- `scripts/detect-admin-cidrs.sh` samples three IP services 10 times each and returns
  every distinct IP as a /32 list.
- `scripts/env.sh` and both Jenkins pipelines use it for `admin_cidrs`.

## Consequences

- SSH is reliable again; the rule allows 2-3 /32s instead of one.
- Detection is probabilistic: a rarely used egress IP can be missed (one IP appeared
  once in 24 lookups). Symptom: occasional timeouts again; rerun the pipeline.
- The detected set can differ between runs, so plans may show an SSH rule change
  even when nothing else changed.
- Proper fix (later): a private overlay network such as Tailscale, so no public SSH port
  is needed at all (would also resolve Checkov CKV_AZURE_119).
