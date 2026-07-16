# governor Lambda — Phase 4

`reserve.py` is pure logic (window rollover, per-window budget,
conditional reservation math, reconciliation) — no AWS SDK, fully unit
tested (`tests/test_reserve.py`, 11 tests, run with
`pip install -r requirements-dev.txt && pytest`).

`handler.py` wraps it with the actual DynamoDB read + conditional write
against the `dark-factory-governor` table (created in
`environments/core/dynamodb.tf`), exposing two entry points:

- `reserve(event)` — `{"app_id": ..., "estimate": ...}` → allow/deny.
- `reconcile_usage(event)` — `{"app_id", "reserved_estimate",
  "actual_tokens"}` → trues up the real spend after the Anthropic API
  call returns.

## Not built yet

- **The Lambda isn't deployed** — no `aws_lambda_function` resource
  exists for this yet, and no Terraform packaging (zip/layer) step. Code
  is written and tested; wiring it into `environments/core` is next.
- **Monthly allocator** (doc's Phase 4 steps 6-7: platform-agent reserved
  slice, per-app fairness floor via dynamic surplus) — see
  `platform/knowledge/open-questions/phase4-monthly-allocator.md`. This
  Lambda assumes `monthly_budget_remaining` is already seeded per app;
  it doesn't decide what that number should be.
- **Park/resume** (doc's Phase 4 second half — `parked_tasks` writes,
  EventBridge Scheduler, resume-dispatcher) — not started.
