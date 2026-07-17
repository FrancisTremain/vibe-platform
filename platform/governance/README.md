# platform/governance

Escalation schema, CODEOWNERS, WAF ACL, OIDC federation, GitHub Apps
(Phases 3, 9.2-9.8, 9.10).

## Done tonight

- Escalation issue schema + templates (`.github/ISSUE_TEMPLATE/`, this
  directory's `CONTRIBUTING.md`).
- `CODEOWNERS` (repo-root `.github/CODEOWNERS`, since this is a monorepo)
  gating IAM/network/security paths.

## Done tonight (cont.)

- **WAF Web ACL** (`waf/`) — AWS Managed Core Rule Set, rate-based rule,
  and a force-target/internal-auth shape-check rule, associated with the
  platform ALB via its SSM-published ARN. The internal-auth check is
  presence/shape only — see
  `platform/knowledge/open-questions/phase9-1-waf-cannot-verify-kms.md`
  for why real cryptographic verification can't live in WAF itself.

## Not done yet
- **checkov/tfsec required CI check** (9.4) — belongs in Phase 7's CI
  workflow; see `/Makefile` and `.github/workflows/`.
- **SQS escalation dispatcher** (Phase 3 automation) — see
  `platform/knowledge/open-questions/phase3-dispatcher.md`.
- **Cross-app suggestion GitHub App** (9.10) — manual creation, same as
  Phase 0's platform GitHub App; not done, needs a human in the GitHub UI.
