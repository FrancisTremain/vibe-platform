# vibe-platform

Dark Factory platform monorepo. Build handoff / design doc:
[references/dark-factory-initial-build.md](references/dark-factory-initial-build.md).

## Layout

- `platform/infra/` — Terraform: platform core, app blue/green module,
  bootstrap (Phase 0, human-run only).
- `platform/governance/` — escalation schema, CODEOWNERS, WAF, OIDC,
  GitHub Apps.
- `platform/knowledge/` — shared LLM wiki + distillation Lambda.
- per-app repos — created later, one per app, not part of this monorepo.

## Status

Phase 0 in progress:
- [x] AWS account created (`506715795629`, `ap-southeast-2`)
- [x] `platform/infra/bootstrap` applied (IAM tag-deny guardrail + GitHub
      OIDC role) — see [platform/infra/bootstrap/README.md](platform/infra/bootstrap/README.md).
      `dark-factory-ci` role: `arn:aws:iam::506715795629:role/dark-factory-ci`
- [x] `dark-factory-bootstrap` IAM user (access key + user itself) deleted
      after the apply — see
      [platform/infra/bootstrap/TOOLING.md](platform/infra/bootstrap/TOOLING.md) step 5.
      Every apply from here on goes through the `dark-factory-ci` OIDC role.
- [ ] GitHub App(s) created — see
      [platform/governance/PHASE0_GITHUB_APP.md](platform/governance/PHASE0_GITHUB_APP.md)
- [ ] `claude auth login` / `ANTHROPIC_API_KEY` set
- [ ] `auto` permission-mode eligibility confirmed

## Overnight build (2026-07-17), while Phase 0's remaining items waited on you

Written and `terraform validate`'d (via `make check` — see `/Makefile`),
**not applied** — see
[open-questions/domain-name.md](platform/knowledge/open-questions/domain-name.md)
for why, and
[assumptions/2026-07-17-no-unsupervised-apply.md](platform/knowledge/assumptions/2026-07-17-no-unsupervised-apply.md)
for the reasoning on holding off applying real infra unsupervised more
generally:

- [x] `platform/infra/environments/state-backend` — S3 Terraform state
      bucket, versioned/encrypted/TLS-only.
- [x] `platform/infra/environments/core` (Phase 1) — VPC, ALB (HTTPS-only,
      ACM + Route53), ECS cluster, egress proxy (Squid, Fargate),
      DynamoDB governor/parked-tasks tables, CodeArtifact, SSM outputs.
      **Blocked on `domain_name`** — see the open question above.
- [x] `platform/infra/modules/app-blue-green` (Phase 2) — reusable
      per-app module: ECR, ECS blue/green service, CodeDeploy with native
      canary traffic shifting, ABAC-scoped per-app task role (Phase 9.9
      pulled forward), force-target listener rules. Validated via
      `environments/apps/_example`.
- [x] `platform/governance` (Phase 3 schema) — escalation issue templates,
      `CODEOWNERS`, `CONTRIBUTING.md`. Automation (SQS dispatcher, WAF)
      not built yet.
- [x] `platform/knowledge` (Phase 6 structure) — `open-questions/` and
      `assumptions/` now hold tonight's decision record; read those
      before anything else in the morning.
- [x] Root `Makefile` + `.github/workflows/ci.yml` (Phase 7) — `make
      check` (fmt, validate, gitleaks) passes clean as of this commit.

**Read first**: everything under
[platform/knowledge/open-questions/](platform/knowledge/open-questions/)
— nothing there is blocking what's already built, but several are worth
a real decision before the next round (most importantly the domain name,
which blocks actually applying Phase 1).

Phase 1+ apply itself starts once you've reviewed the plan and the domain
question above.