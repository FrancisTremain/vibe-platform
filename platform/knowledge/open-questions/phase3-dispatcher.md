---
status: open
occurred_at: 2026-07-17
evidence: [platform/governance/CONTRIBUTING.md]
---

# Phase 3 SQS escalation dispatcher not built yet

Tonight's governance work covers the *schema* (issue templates, labels,
CODEOWNERS, the bypass-rule definition) but not the actual automation:
the SQS queue, the event-driven dispatcher Lambda that invokes the
platform agent against its reserved budget slice, or the Slack posting
for escalations/bypass events.

**Not blocking**: escalations can be filed manually as GitHub issues
right now using the templates; they just don't yet auto-trigger a
platform-agent session.

**Needs from you**: sequencing, and one real decision when you get to it
— what actually invokes the platform agent on a new `escalation:app`
issue (a GitHub Actions workflow calling `claude -p` headless, vs. a
Lambda subscribed to the SQS queue that shells out, vs. something else).
The doc mentions both an SQS queue and "an event-driven dispatcher
invokes the platform agent" without fully specifying which compute runs
that dispatcher — worth deciding deliberately rather than defaulting.
