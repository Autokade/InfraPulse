# ADR 0002: No DevTestLab auto-shutdown in indiasouthcentral

Date: 2026-12-13
Status: Accepted

## Context

The VM module created a `Microsoft.DevTestLab/schedules` daily shutdown per VM as a cost
safety net. Azure rejected it: `LocationNotAvailableForResourceType`; the resource type is
not offered in `indiasouthcentral` (it is in `centralindia` and `southindia`).

## Decision

- Make the schedule optional in the VM module (`auto_shutdown_enabled`, default `true`).
- Disable it in `envs/dev` while we stay in `indiasouthcentral`.
- The safety net moves to a scheduled Jenkins job that sets `vms_enabled=false` nightly.

## Consequences

- Until that Jenkins job exists, tearing VMs down after each session is a manual step.
- Moving to a region that supports schedules would only need `auto_shutdown_enabled = true`.
- Lesson: newer regions can lack services; check availability before committing to a region.
