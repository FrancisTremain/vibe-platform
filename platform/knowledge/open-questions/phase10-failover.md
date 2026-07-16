---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/environments/core/egress-proxy.tf]
---

# Phase 10 dual-proxy failover not yet built

`environments/core` currently runs a single egress-proxy ECS task
(`desired_count = 1`, one AZ via wherever Fargate schedules it). The build
doc's Phase 10 calls for blue/green tasks across two AZs with a
Route53-private-hosted-zone health-check failover.

**Not blocking**: the platform functions with a single proxy task; this
is a resilience improvement, not a correctness gap like the interface
endpoints one. Deferred to keep tonight's Phase 1 scope reviewable as one
piece, per
`platform/knowledge/assumptions/2026-07-17-no-unsupervised-apply.md`.

**Needs from you**: not a decision really — just sequencing. Worth doing
before Phase 1 goes live for real traffic, since the doc correctly calls
this "the one genuine platform SPOF." Flagging as open rather than just
doing it because it touches the same egress-proxy resources as the
interface-endpoints assumption above, and I'd rather you see both before
more changes land on top.
