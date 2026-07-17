---
status: resolved
confidence: medium
times_cited: 0
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/lambdas/log-kickoff]
---

# Decision: no per-event Haiku prompt-injection call — layered defense instead

Originally logged as an open question ("the doc requires a Haiku
classification step, not built yet"). Resolved by explicit user
direction after discussing cost and what it actually mitigates.

**What was rejected, not just deferred**: an LLM call on every
log-triggered event to classify prompt-injection risk before the content
reaches a fix agent, whether via Anthropic's API or Bedrock. Two reasons:
cost (a separate per-token spend, not covered by the Claude Code
subscription regardless of which provider), and — more importantly — it
solves a narrower problem than it first appears to, given what else this
platform already does.

**What replaces it**: the regex pre-filter (`classify.py`'s
`looks_suspicious`) is now the *permanent* first-line check, not a
placeholder. Behind it, this is explicitly a "check and merge if it
looks good, escalate only sometimes" factory (the user's framing,
matching the build doc's original design) — not a system where a human
reviews every fix. The layers that make that safe without a per-event LLM
call:

1. **Required CI checks** (tests/build/lint + tfsec/checkov) — a
   dangerous or broken diff can't pass regardless of who/what wrote it.
2. **`CODEOWNERS`** — IAM/network/security paths always require human
   review, no matter how confident the agent is. This is the actual
   "escalate sometimes" boundary for the highest-risk category of change.
3. **Network/IAM isolation** (Phase 9.9, closed out tonight) — bounds
   blast radius even if something did get through.
4. **The regex pre-filter** — catches the obvious cases for free.

**Confidence marked `medium`, not `high`**: this is a real security
tradeoff, not a free lunch — a sufficiently subtle injection that (a)
doesn't match the regex, (b) doesn't touch a CODEOWNERS-gated path, and
(c) still produces CI-green code could theoretically merge unreviewed.
That residual risk is accepted deliberately, not overlooked.

**What's NOT yet true, and matters**: none of layers 1-2 are actually
*enforced* yet — see `phase5-branch-protection.md`. Until a branch
protection rule requires the CI check and CODEOWNERS review before merge
is even possible, "auto-merge if it looks good" isn't gated by anything
at the GitHub level.
