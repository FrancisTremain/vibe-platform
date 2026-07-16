# platform/governance — escalation schema contract

Escalations are filed as GitHub Issues using the templates in
`.github/ISSUE_TEMPLATE/` (repo root — GitHub only reads issue templates
from the repo root's `.github/`, not from subdirectories, which is why
they aren't under `platform/governance/` itself even though this file
conceptually belongs to that component).

## The chain

App agent (worker) → Platform agent (Opus-tier, "senior") → Human. No
skipping tiers — a worker never files a `needs-human` issue directly
except through the platform agent triaging it there.

## Labels

- `escalation:app` — filed by a worker agent, addressed to the platform
  agent.
- `escalation:platform` — filed by (or on behalf of) the platform agent,
  addressed to a human.
- `needs-human` — the terminal label. Anything security-posture-relevant
  gets this automatically (see the issue template's checkbox) — the
  platform agent may add a risk assessment but never auto-approves this
  category, ever. No exceptions, regardless of severity or urgency.

## Bypass rule

`trigger_source: customer_reported` AND `severity: P1_outage` bypasses
the token governor (Phase 4) — tagged at ingestion by the SQS
escalation-queue dispatcher, no LLM call needed to classify. This is a
mechanical rule on the two fields, not a judgment call, so it belongs in
the dispatcher's code, not in agent instructions that could be
second-guessed under pressure.

## What's not built yet

- The SQS escalation queue and its event-driven dispatcher (routes a
  filed `escalation:app` issue to a platform-agent invocation against its
  own reserved budget slice) — Phase 3's actual automation, not just the
  schema. See `platform/knowledge/open-questions/phase3-dispatcher.md`.
- The Slack one-line-summary posting for escalations/bypass events.
