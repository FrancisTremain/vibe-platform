# Bootstrap — Phase 0 (human-run only)

This directory is the **one apply that isn't done via OIDC**, because OIDC
doesn't exist yet. Everything in here is applied by a human, using their own
root/admin AWS credentials, from their own machine — never by a Claude Code
session. Once it succeeds, every later apply (Phase 1 onward) goes through
the `dark-factory-ci` role via GitHub OIDC, and no static AWS keys touch
GitHub again.

## What this creates

1. `iam-deny-policy.tf` — an account-level guardrail: an explicit `Deny` on
   mutating actions against resources that aren't tagged
   `Project=dark-factory`, attached to the build/CI role (not to your own
   admin user — don't lock yourself out).
2. `github-oidc.tf` — the GitHub Actions OIDC identity provider, plus the
   `dark-factory-ci` IAM role that subsequent Terraform applies assume
   instead of static keys.

## Honest limitation of the deny policy

Read this before treating the tag-deny policy as an airtight fence. AWS's
`aws:ResourceTag`/`aws:RequestTag` condition keys are only honored by
services/actions that implement ABAC support for them. The policy in
`iam-deny-policy.tf` covers the services this project actually uses (EC2,
ECS, ECR, DynamoDB, Lambda, S3, ELB, SSM, KMS, Step Functions, EventBridge,
SQS, CloudWatch Logs, ACM, Route53, CodeDeploy, CodeArtifact, WAFv2) with the
standard `RequestTag`/`ResourceTag`-with-`IfExists` pattern. It is a strong
guardrail, not a mathematical guarantee — a handful of AWS APIs (IAM itself,
some global/account-level settings) don't support resource-tag conditions at
all, which is why `iam-deny-policy.tf` also carries a small explicit deny
list for the specific untaggable actions this project cares about (touching
the default VPC, creating IAM users, modifying the account's own IAM
policies). Review it yourself before applying — don't take "enforced by
policy" as a substitute for your own read of what it actually denies.

## Steps (do these yourself, in order)

```bash
cd platform/infra/bootstrap
terraform init
terraform plan   # read it — this is the one plan in this whole project
                  # that runs under your personal admin credentials
terraform apply
```

After apply succeeds, note the outputs (`ci_role_arn`, `oidc_provider_arn`)
— `platform/governance`'s CI workflows and `platform/infra`'s later applies
reference `ci_role_arn` to assume the role via OIDC.

Then, still by hand (Terraform can't do these):
- Create the GitHub App described in the main build doc (Phase 0 item 4):
  org/account settings → Developer settings → GitHub Apps → New GitHub App.
  Permissions: `contents:write`, `pull_requests:write`, `issues:write`.
  Install it on the `vibe-platform` repo only. Generate its private key and
  store it in SSM: `aws ssm put-parameter --name /platform/github-app/private-key
  --type SecureString --value file://path-to-key.pem`.
- `claude auth login` (or set `ANTHROPIC_API_KEY` for headless/CI use) — one
  login covers the whole monorepo, since Claude Code sessions are scoped to
  a working directory within it, not a separate repo per component.
- Confirm your account's eligibility for `--permission-mode auto` before
  relying on it in the build sessions.

Only after all of the above should any `claude -p` session run against this
repo's later phases.
