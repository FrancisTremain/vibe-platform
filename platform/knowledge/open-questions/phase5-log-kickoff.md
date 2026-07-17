---
status: open
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/lambdas/log-kickoff, platform/infra/environments/core/log-kickoff.tf]
---

# Phase 5 log-triggered agent kickoff — now partially built

Update: this was fully unbuilt as of the last entry; now real and tested:

- `classify.py` — trigger/severity classification, the mechanical bypass
  rule, and a regex prompt-injection pre-filter. 8 unit tests.
- `handler.py` — decodes the CloudWatch Logs subscription payload, calls
  the governor Lambda, starts the Step Functions execution.
- A Step Functions state machine (`GovernorCheck` -> `PromptInjectionGate`
  -> `RunFixAgent`/`EscalateForInjectionReview`) with failure handling.
- `modules/app-blue-green`'s `log_subscription_destination_arn` can now
  be wired to this Lambda's ARN (previously always `null` since nothing
  existed to point at) — not yet done in `environments/apps/_example`,
  since wiring it means committing to using it for a real app.

**Update 2**: the Haiku prompt-injection call is no longer planned at
all — see `phase5-haiku-injection-check.md`, resolved by explicit
decision: the regex pre-filter is the permanent gate, backed by required
CI checks + CODEOWNERS + network isolation instead of a per-event LLM
call. This is a "check and merge if it looks good, escalate only
sometimes" factory, not a human-reviews-everything one.

**Still not real**:
- The fix-agent's actual container image — the ECS task definition runs
  a `busybox:latest` placeholder that does nothing. No `claude -p`
  invocation, no repo checkout, no fix-and-PR logic exists yet. Once
  built, it should open a PR and enable GitHub's auto-merge on it
  (`gh pr merge --auto`) rather than merging directly itself — the actual
  merge gate is required CI checks + CODEOWNERS, not the agent's own
  judgment.
- GitHub escalation-issue filing on the failure path (ambiguous/stuck
  cases, or CODEOWNERS-gated paths) — stubbed in `handler.py`, same gap
  as `phase3-dispatcher.md`.
- Branch protection isn't configured, so the CI-checks-required and
  CODEOWNERS-review-required guarantees this whole design leans on
  aren't actually enforced yet — see `phase5-branch-protection.md`.

**Not blocking**: `terraform validate` passes; the orchestration
plumbing (governor check -> injection gate -> ECS RunTask -> failure
handling) is provable today even with a placeholder image — replacing it
doesn't require touching the state machine's shape.

**Needs from you**: sequencing — the real fix-agent image is a
substantial build (whatever `claude -p` invocation + repo access +
fix-and-PR-with-auto-merge instruction looks like) — worth scoping as
its own session rather than folding into infra scaffolding. Branch
protection is a 5-minute GitHub setting and probably worth doing sooner.
