---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/modules/app-blue-green/alb-listener-rules.tf]
---

# Phase 9.1 internal-auth KMS token Lambda not built yet

The force-target ALB listener rules (`alb-listener-rules.tf`) route on
the `X-Force-Target` header, but per the doc the actual security gate is
a WAF rule (platform/governance) requiring a valid, short-lived
KMS-signed `X-Internal-Auth` token minted by a small internal Lambda.
Neither the Lambda nor the WAF Web ACL exist yet — right now the
force-target rules would accept the header from anyone who can reach the
ALB, with no auth check at all.

**Not blocking Phase 1/2 apply** — this only matters once the WAF/Lambda
land; until then, simplest mitigation is not exposing the force-target
capability operationally (don't tell anyone the header trick works) and
prioritizing this before relying on force-target for anything real.

**Needs from you**: sequencing, and worth treating as higher-priority than
Phase 5 above — an unauthenticated traffic-routing override is a real gap
if left long, even if nothing currently advertises it.
