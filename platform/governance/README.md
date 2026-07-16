# platform/governance

Escalation schema, CODEOWNERS, WAF ACL, OIDC federation, GitHub Apps
(Phases 3, 9.2-9.8, 9.10).

## Done tonight

- Escalation issue schema + templates (`.github/ISSUE_TEMPLATE/`, this
  directory's `CONTRIBUTING.md`).
- `CODEOWNERS` (repo-root `.github/CODEOWNERS`, since this is a monorepo)
  gating IAM/network/security paths.

## Not done yet

- **WAF Web ACL** (9.1) — needs `platform/infra/environments/core`'s KMS
  key/Lambda ARNs (not built — see
  `platform/knowledge/open-questions/phase9-1-internal-auth.md`), so this
  can't be meaningfully written until that exists.
- **checkov/tfsec required CI check** (9.4) — belongs in Phase 7's CI
  workflow; see `/Makefile` and `.github/workflows/`.
- **SQS escalation dispatcher** (Phase 3 automation) — see
  `platform/knowledge/open-questions/phase3-dispatcher.md`.
- **Cross-app suggestion GitHub App** (9.10) — manual creation, same as
  Phase 0's platform GitHub App; not done, needs a human in the GitHub UI.
