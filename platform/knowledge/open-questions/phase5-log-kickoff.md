---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/modules/app-blue-green/logs.tf]
---

# Phase 5 log-triggered agent kickoff Lambda not built yet

`modules/app-blue-green` accepts `log_subscription_destination_arn` (default
`null`) so an app's CloudWatch log group *can* subscribe to a Lambda that
classifies errors and kicks off a fix-and-PR agent run, per the doc's
Phase 5. That Lambda itself — classification, governor check,
prompt-injection framing, Step Functions state machine — doesn't exist
yet.

**Not blocking**: apps deploy and run fine without it; they just don't
get automatic error-triggered agent fixes yet.

**Needs from you**: not a decision, just sequencing — this is real,
non-trivial build work (the doc's own suggested build session budgets
$200/8h for platform-infra's Phases 1,2,4,5,8,9.1,9.9,10 combined). Next
in line after tonight's Phase 1/2 scaffolding, if you want me to keep
going on it.
