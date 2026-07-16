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

**Still not real**:
- The Haiku prompt-injection classification the doc requires — see
  `phase5-haiku-injection-check.md`. The state machine's gate currently
  only has the regex pre-filter behind it.
- The fix-agent's actual container image — the ECS task definition runs
  a `busybox:latest` placeholder that does nothing. No `claude -p`
  invocation, no repo checkout, no fix-and-PR logic exists yet.
- GitHub escalation-issue filing on ambiguous/stuck cases — stubbed in
  `handler.py`, same gap as `phase3-dispatcher.md`.

**Not blocking**: `terraform validate` passes; the orchestration
plumbing (governor check -> injection gate -> ECS RunTask -> failure
handling) is provable today even with a placeholder image and a stubbed
Haiku call — replacing those two doesn't require touching the state
machine's shape.

**Needs from you**: sequencing — the real fix-agent image is a
substantial build (whatever `claude -p` invocation + repo access +
fix-and-PR instruction looks like) — worth scoping as its own session
rather than folding into infra scaffolding.
