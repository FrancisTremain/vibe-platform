---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/environments/core/variables.tf]
---

# Egress proxy allowlist beyond the two defaults

The build doc itself flags this as unresolved: "Initial NAT/proxy domain
allowlist beyond `github.com`/`api.anthropic.com` — anything else should
escalate through Phase 3." I implemented the two defaults from the doc
(not a new decision on my part) in `environments/core/variables.tf`
(`egress_allowlist_domains`), but did not add anything beyond them.

**Not blocking Phase 1 build/apply** — the platform works with just these
two. This matters once real apps need to reach package registries
(npmjs/PyPI go through CodeArtifact, which is already provisioned, so
those shouldn't need direct allowlisting), other AI providers, monitoring
SaaS, etc.

**Needs from you**: nothing yet — surfacing this now so it's not
forgotten, per the doc's own note. Add domains here as they come up, or
decide the process should really be "escalate through Phase 3" once that
queue exists rather than editing this list by hand.
