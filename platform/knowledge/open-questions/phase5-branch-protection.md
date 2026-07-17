---
status: open
occurred_at: 2026-07-17
evidence: [.github/workflows/ci.yml, .github/CODEOWNERS]
---

# Branch protection isn't configured — CI checks and CODEOWNERS aren't actually enforced yet

Surfaced while resolving `phase5-haiku-injection-check.md`: this repo's
safety model for autonomous merges relies on required CI checks (tests,
tfsec/checkov) and `CODEOWNERS`-gated review actually blocking a merge.
Neither the CI workflow nor `CODEOWNERS` do that on their own — GitHub
only enforces them if a **branch protection rule** on `main` says
"require these status checks" and "require review from code owners."

**Not configured yet**: no branch protection rule exists on this repo.
Right now, nothing stops a direct push to `main` or a merge with failing
CI or without CODEOWNERS review — the files exist, but they're advisory
only until this is set.

**Not blocking tonight's work**: nothing has been merged or pushed
anywhere (all work is local commits on `build/overnight-phase1-2-3-7`).
This matters once real fix-agent PRs start flowing and "auto-merge if it
looks good" needs to be an actually-enforced guarantee, not an
assumption.

**Needs from you**: this is a GitHub repo setting (Settings → Branches →
Branch protection rules), or scriptable via `gh api
repos/:owner/:repo/branches/main/protection` — not something Terraform
manages without adding the GitHub provider + a token, which is its own
small decision (worth it once there's enough repo-config-as-code to
justify it, probably not yet for one rule). Minimum needed: require the
`make check`/CI status check, require CODEOWNERS review, disallow direct
pushes to `main`.
