# ADR 0003: Checkov findings - fixes and accepted risks

Date: 2026-12-13
Status: Accepted

Initial scan: 64 passed, 10 failed. Each finding is fixed or skipped in code
with `#checkov:skip=<ID>:<reason>` next to the resource. Checkov is then a hard gate.

## Fixed

| Check | Change |
|---|---|
| CKV2_AZURE_40 | State storage: `shared_access_key_enabled = false`, `default_to_oauth_authentication = true`; provider uses `storage_use_azuread` |
| CKV2_AZURE_41 | State storage: SAS expiration policy (1 day) |
| CKV_AZURE_50 | VMs: `allow_extension_operations = false` (Ansible over SSH instead) |

## Accepted (skipped) with reasons

| Check | Reason | Would change if |
|---|---|---|
| CKV_AZURE_206 (geo-replication) | Cost; state is small, versioned, soft-deleted | State held anything irreplaceable |
| CKV_AZURE_33 (queue logging) | Queue service unused | Queues were used |
| CKV_AZURE_59 (public network access) | Entra-only auth; IP allowlist breaks on dynamic home IP | Static IP or self-hosted agent inside the VNet |
| CKV2_AZURE_1 (customer-managed key) | Needs Key Vault; no compliance requirement | Compliance required it |
| CKV2_AZURE_33 (private endpoint) | Paid; laptop not in the VNet | Agents ran inside the VNet |
| CKV2_AZURE_21 (blob read logging) | Needs paid log destination | Revisit in observability phase |
| CKV_AZURE_119 (public IP on NIC) | SSH only from admin IP; Bastion/VPN are paid | Budget for Bastion or a VPN |

Most skips trade production-grade controls for zero cost on a student subscription.
