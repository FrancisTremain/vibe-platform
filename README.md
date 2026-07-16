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

Everything below is written and `terraform validate`'d (`make check` —
fmt + validate across 5 root modules + gitleaks, all green) or unit
tested where it's application code — **nothing has been applied to real
AWS** beyond the Phase 0 bootstrap. See
[open-questions/domain-name.md](platform/knowledge/open-questions/domain-name.md)
(blocks applying Phase 1 for real) and
[assumptions/2026-07-17-no-unsupervised-apply.md](platform/knowledge/assumptions/2026-07-17-no-unsupervised-apply.md)
(why nothing gets applied unsupervised).

**Terraform** (`platform/infra/`, all in `environments/core` unless noted):
- [x] `environments/state-backend` — S3 Terraform state bucket.
- [x] `environments/core` (Phase 1) — VPC, ALB, ECS cluster, egress proxy,
      DynamoDB, CodeArtifact, SSM outputs.
- [x] `modules/app-blue-green` (Phase 2) — reusable per-app module: ECR,
      ECS blue/green + native CodeDeploy canary, ABAC task role (Phase
      9.9), force-target listener rules. Validated via
      `environments/apps/_example`.
- [x] Phase 9.9 network isolation — task/fix-agent security groups scoped
      to the egress-proxy + VPC-endpoints SGs, no `0.0.0.0/0` egress
      anywhere. Plus a platform-wide ABAC cross-app IAM deny guardrail on
      every app task role.
- [x] `platform/governance/waf` (Phase 9.1) — WAF Web ACL (managed core
      rules, rate limit, force-target/internal-auth shape check).
- [x] `landing-page.tf` (Phase 8) — CloudFront + S3 deploy footnote at
      `status.<domain>`.
- [x] `log-kickoff.tf` (Phase 5) — deploys the governor Lambda (below) for
      the first time, plus the log-kickoff classifier Lambda and a Step
      Functions state machine; fix-agent ECS task runs a placeholder image
      on purpose.
- [x] `internal-auth.tf` (Phase 9.1) — KMS signing key + mint/verify Lambdas.
- [x] `phase10-failover.tf` — blue/green egress-proxy services +
      CloudWatch-alarm-backed Route53 failover. **Unverified against real
      AWS** — see the low-confidence assumption entry.

**Application code, unit tested, no AWS needed to run the tests**
(`pip install -r requirements-dev.txt && pytest` in each directory):
- [x] `lambdas/governor` (Phase 4, partial) — rolling-window reservation +
      reconciliation. **11 tests.** Monthly fairness-floor policy (doc
      steps 6-7) needs a human product decision, not implemented.
- [x] `lambdas/internal-auth` (Phase 9.1) — KMS token payload/expiry logic.
      **6 tests.** WAF can't verify a KMS signature (architectural limit,
      not a shortcut) — real verification point still needs a decision.
- [x] `lambdas/log-kickoff` (Phase 5) — trigger/severity classification,
      the mechanical governor-bypass rule, a prompt-injection regex
      pre-filter. **8 tests.** Haiku injection check and the real
      fix-agent image are loud `NotImplementedError` stubs, not silent
      no-ops.
- [x] `lambdas/distillation` (Phase 6) — frontmatter schema, citation-based
      promotion, decay-sweep, PII regex pre-filter. **21 tests** (one
      dogfoods a real file from `platform/knowledge/`). Logic only — no
      handler/Terraform/deployment yet.
- [x] `platform/governance` (Phase 3 schema) — escalation issue templates,
      `CODEOWNERS`, `CONTRIBUTING.md`. SQS dispatcher automation not built.
- [x] `platform/knowledge` (Phase 6 structure) — `open-questions/` (10
      entries) and `assumptions/` (4 entries) hold the full decision
      record; **read those before anything else.**
- [x] Root `Makefile` + `.github/workflows/ci.yml` (Phase 7).

**46 unit tests total, all passing, zero AWS credentials required to run
any of them.**

**Not started at all**: Phase 3's SQS dispatcher, Phase 4's monthly
allocator, Phase 6's event trigger/Haiku clustering/PR-writing, Phase 5's
real fix-agent image, Phase 9.1's real signature-verification call site,
Phase 10's CI gate. Each has its own `open-questions/` entry — most are
blocked on either a live Anthropic API key, GitHub App credentials, or a
real product/policy decision, not on more Terraform.

**Read first**: everything under
[platform/knowledge/open-questions/](platform/knowledge/open-questions/)
— nothing there blocks what's already built, but several want a real
decision (domain name; the WAF/KMS verification gap; Phase 4's fairness
policy).

All of tonight's work is on branch `build/overnight-phase1-2-3-7`
(10 commits), not merged to `main`, not pushed to the remote. `main` is
untouched. Review the diff; Phase 1+ apply starts once you've reviewed
the plan and the domain question above.