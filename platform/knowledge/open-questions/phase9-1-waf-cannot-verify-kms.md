---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/lambdas/internal-auth, platform/governance]
---

# WAF cannot cryptographically verify the KMS-signed X-Internal-Auth token

Built tonight: a KMS asymmetric key + mint Lambda
(`platform/infra/lambdas/internal-auth/mint_handler.py`) that produces a
~60s-lived, KMS-signed `X-Internal-Auth` token, plus `verify_handler.py`
that checks one via `kms:Verify`. Both are IAM-invoke-gated (each app's
task role needs an explicit `lambda:InvokeFunction` grant — no shared
secret). Payload/expiry logic is pure and unit tested (6 tests).

**The gap**: AWS WAF Web ACL rules are declarative string/regex/size
matches evaluated inline by the WAF engine — they cannot call an external
service (KMS, Lambda) mid-request to verify a signature. So the doc's
"WAF rule requiring X-Force-Target to be accompanied by a valid
X-Internal-Auth value" can only mean WAF checks the header's *shape*
(present, matches `^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$`), not that it's
cryptographically valid or unexpired. This isn't a shortcut I took — it's
what WAF can architecturally do, full stop.

**What still needs deciding**: where does real verification happen?
Two real options, not yet chosen:
1. **App-side**: each app's own request-handling code calls
   `verify_handler.py`'s logic (or the Lambda) before honoring
   force-target semantics for that request. Simple, but means every app
   needs this wired in — an easy thing for an app to forget.
2. **A Lambda in front of the ALB target**: harder with ALB (unlike
   CloudFront, ALB doesn't have a clean "verify then continue to a
   different target group" primitive — an ALB Lambda target returns a
   full response, it can't conditionally forward).

**Not blocking**: the mint/verify Lambdas work and are tested regardless
of which caller ends up using them. WAF's shape-check is still a real,
if partial, mitigation (blocks casual/malformed header attempts). But
until one of the two options above is built, the force-target routing
rules (`alb-listener-rules.tf`) have no cryptographic gate in front of
them — flagged already in
`platform/knowledge/open-questions/phase9-1-internal-auth.md`, this entry
adds the specific reason why WAF alone can't close it.

**Needs from you**: pick option 1 or 2 (or something else) — this is an
architecture decision with real security weight, not a default I should
pick.
