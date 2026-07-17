---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/lambdas/distillation]
---

# Phase 6 distillation pipeline — pure logic only, not deployed

Built tonight: `schema.py`, `promotion.py`, `decay.py`, `pii_scan.py` —
21 unit tests, all pure (no AWS/LLM calls). Same pattern as Phase 5's
`classify.py`: the decidable-without-an-API-call parts are real and
tested; the parts needing a live Haiku call or external service are not.

**Not built**: the actual orchestrator/handler, any Terraform (no Lambda
deployed, unlike governor/internal-auth/log-kickoff), the event trigger
(doc says "every closed escalation/resolved experiment writes an
`inbox/` stub the moment it closes" — needs something watching for that
commit and firing the distillation pass, likely a GitHub webhook or a
scheduled EventBridge sweep), the Haiku `find_related()` clustering call,
Semble MCP integration (`.mcp.json` wiring + "verified with a real
query"), and writing results back via PR (needs GitHub App credentials,
same gap as `phase3-dispatcher.md`).

**Not blocking**: nothing currently depends on this running — the
knowledge base itself (open-questions/, assumptions/) works fine as
plain files humans and agents read directly; this pipeline is what would
eventually automate promotion/decay instead of someone doing it by hand.

**Needs from you**: sequencing (this is a substantial build, similar
scope to Phase 5's fix-agent image) and one real decision — GitHub
webhook vs. scheduled sweep for the trigger, which changes the
architecture meaningfully (push-based needs a public endpoint or GitHub
App webhook delivery; pull-based sweep is simpler but adds latency
between an inbox/ write and its distillation).
