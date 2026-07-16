# Project constraints — platform/governance

- Work on a branch named `build/<slug>`, never commit directly to `main`.
- Commit after each independently-working increment.
- Every resource created must carry the `Project=dark-factory` tag,
  enforced via the AWS provider's default_tags block. Never target a
  resource lacking this tag.
- Reference `platform/infra`'s resources only via SSM Parameter Store
  lookups (`/platform/*`), never raw Terraform remote state — this
  component has no legitimate reason to read `platform/infra`'s state file
  directly, even though both live in the same repo/checkout.
- Before claiming any verification condition is met, write the actual output
  of the command that proves it to `.claude-verification/<name>.txt`,
  committed alongside the change. A claim with no corresponding file is not
  trustworthy.
- If you find yourself trying to make a check pass without the underlying
  goal being genuinely true, stop and write a note in `NOTES.md` instead of
  proceeding.
- On any abort (budget cap, timeout, repeated failure): summarize what
  exists vs. what's still pending to `NOTES.md` before stopping.
- Security posture changes (WAF rules, CODEOWNERS scope, OIDC trust policy)
  always get a `needs-human` label on their PR/issue and never merge without
  a human approval — no auto-approve path for this category, ever.
- CODEOWNERS on `**/iam/**`, `**/network/**`, `**/security/**` is itself a
  security-relevant file — changing it is subject to the same rule above.
