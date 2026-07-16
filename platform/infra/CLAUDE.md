# Project constraints — platform/infra

- Work on a branch named `build/<slug>`, never commit directly to `main`.
- Commit after each independently-working increment.
- Every resource created must carry the `Project=dark-factory` tag (and
  `app_name` where applicable), enforced via the AWS provider's default_tags
  block. Never target a resource lacking this tag. Never touch the default VPC.
- Before claiming any verification condition is met, write the actual output
  of the command that proves it to `.claude-verification/<name>.txt`, committed
  alongside the change. A claim with no corresponding file is not trustworthy.
- If you find yourself trying to make a check pass without the underlying goal
  being genuinely true, stop and write a note in `NOTES.md` instead of proceeding.
- On any abort (budget cap, timeout, repeated failure): run `terraform plan`
  against current state and write a summary of what exists vs. what's still
  pending to `NOTES.md` before stopping, so no resource is left ambiguous.
- Security/network/IAM-relevant changes still require human review via
  CODEOWNERS at PR-merge time — this session may prepare and commit them,
  but should not expect or need merge rights to `main`.
- `bootstrap/` is out of scope for every session except the human running it
  by hand once (Phase 0). Never re-apply or modify it from an agent session
  without explicit human instruction — it holds the OIDC provider and IAM
  role every other apply in this repo depends on.
- Terraform state: `environments/core` and each `environments/apps/<name>`
  each get their own S3 backend key (`apps/<name>/terraform.tfstate` for
  apps, a separate key for core). Never point two environments at the same
  state key.
