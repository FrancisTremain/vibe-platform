---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/environments/core/phase10-failover.tf]
---

# Phase 10's CI gate ("block apply while failed over") not wired up

The doc's design: the failover alarm also writes a flag to SSM, and
CI checks that flag before allowing `terraform apply` to proceed —
"fails fast with a clear message if the platform is in a failed-over
state, so nothing changes about the degraded component until blue
recovers," reusing the 9.4 checkov/tfsec CI-gate pattern.

**What exists**: `phase10-failover.tf` has a placeholder SSM parameter
(`/platform/egress-proxy/failover-state`, hardcoded to `"nominal"`) so
the shape exists, but nothing ever updates it automatically — that needs
an EventBridge rule on the alarm's state-change event invoking a small
Lambda (or similar) to write the real state. `.github/workflows/ci.yml`
also doesn't check this flag yet.

**Not blocking**: this is a safety-net for an incident scenario
(mid-failover apply), not something that affects normal operation.

**Needs from you**: sequencing only — worth doing once the failover
itself (see the `2026-07-17-phase10-failover-unverified.md` assumption)
has been smoke-tested for real, since there's little point gating CI on
a signal that hasn't been proven to fire correctly yet.
