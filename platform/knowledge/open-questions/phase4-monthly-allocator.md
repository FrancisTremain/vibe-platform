---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/lambdas/governor]
---

# Phase 4 monthly allocator (fairness floor + platform-agent slice) not designed

The governor Lambda's `reserve.py`/`handler.py` (written and unit tested
tonight) implement the doc's Phase 4 steps 1-5 cleanly: rolling 5h
window, per-window budget as a function of *one app's own*
`monthly_budget_remaining`, atomic conditional reservation, reconciliation.

Steps 6-7 are different in kind — they're about **what
`monthly_budget_remaining` gets set to in the first place**, across all
apps collectively:

- Step 6: reserve a fixed slice for platform-agent (Opus) escalation
  calls, separate from routine app-agent spend.
- Step 7: per-app fairness floor (minimum guaranteed tokens/window per
  active app) with a "dynamic-surplus formula" allocating headroom above
  the floor.

**Why I didn't just implement something**: this is a real product/policy
decision (how much does the platform agent get vs. apps; what counts as
"active" for the floor; how surplus gets split when multiple apps want
more than their floor at once) with cost and fairness consequences, not
a mechanical detail. Guessing wrong here means either the platform agent
starves during a real incident, or one noisy app crowds out others —
exactly the failure mode the doc calls out. Belongs in `open-questions/`
under this repo's own schema rule, not `assumptions/`.

**What exists to build on**: `reserve.py`'s `GovernorState` already has
the right shape (`monthly_budget_remaining` per app+window) — a monthly
allocator job just needs to compute and write that value periodically
(e.g. a scheduled Lambda, once a day or on app onboarding/offboarding),
reading total platform monthly budget from... somewhere not yet decided
either (Cost Explorer? a Terraform variable? SSM parameter set by hand?).

**Needs from you**: the actual policy (floor amount or formula,
platform-agent percentage, and where the platform-wide monthly ceiling
number itself lives).
