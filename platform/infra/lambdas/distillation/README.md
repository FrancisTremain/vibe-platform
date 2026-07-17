# distillation — Phase 6

Pure logic only tonight — **no `handler.py`, no Terraform, not deployed**
(unlike `governor/`, `internal-auth/`, and `log-kickoff/`, which all have
real `aws_lambda_function` resources in `environments/core`). Four
modules, 21 passing unit tests total (including one that dogfoods a real
file from `platform/knowledge/assumptions/`):

- `schema.py` — frontmatter parsing/validation for
  `platform/knowledge/{candidates,patterns,anti-patterns,experiments}/`
  entries, per the schema in `platform/knowledge/CONTRIBUTING.md`.
- `promotion.py` — the doc's citation-count promotion rule
  (candidates → patterns once cited by ≥2 *distinct* apps; anti-patterns
  promotion is always `requires_human`, no automatic path exists at all).
- `decay.py` — the daily decay sweep decision (uncited patterns/ entries
  → archive/ after 90 days, a value the doc doesn't specify — see
  `platform/knowledge/assumptions/2026-07-17-misc-infra-defaults.md`).
- `pii_scan.py` — regex pre-filter (email/phone/SSN/credit-card/AWS-key
  shapes) between `inbox/` and `candidates/`. Explicitly the *cheap first
  half* of the doc's "regex + Haiku classification pass" — not a
  complete PII gate on its own.

## Not built

The actual event-driven pipeline this logic plugs into: an `inbox/`
commit webhook or EventBridge rule, the Haiku clustering/summarization
call (`find_related()` in the doc's language), Semble MCP wiring, and
writing results back via PR. See
`platform/knowledge/open-questions/phase6-distillation-lambda.md`.
