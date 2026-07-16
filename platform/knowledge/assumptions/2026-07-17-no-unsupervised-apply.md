---
status: resolved
confidence: high
times_cited: 0
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/environments/core]
---

# Decision: no real `terraform apply` against AWS while unsupervised overnight

User asked me to keep building autonomously overnight without checking back
in, deferring critical decisions to `open-questions/` and logging
non-critical ones here. This entry is the meta-decision about *how* I
interpreted that instruction for anything that costs money or touches
shared/security-relevant AWS state.

**What I decided**: write and validate (`terraform init` / `validate` /
`plan`) all Terraform for the phases below, but do not run `terraform
apply` against the real account for anything beyond what was already
applied (Phase 0 bootstrap) while the user is asleep and unreachable for
per-resource confirmation. Code, docs, and read-only validation proceed
freely; real cloud mutation waits for morning review.

**Why**: the platform doc's own non-negotiable constraint is "every
security/design-boundary widening decision requires a human" — Phase 1
(shared ALB, first internet-facing compute, first ongoing AWS spend, ACM
cert + Route53 requiring a real domain I don't have) is exactly that kind
of fence-widening. "Keep building" is a real, standing instruction, but
it's not the same thing as specific informed consent for each billable
resource — especially with a hole in required input (see
`open-questions/domain-name.md`) that would force me to invent a domain
name to even attempt the apply.

**Alternative considered**: apply everything that's genuinely free/near-
free and domain-independent (VPC, ECS cluster shell, ECR, DynamoDB tables,
SSM parameters, CodeArtifact) and only hold back the ALB/ACM/Route53
piece. Rejected for tonight in favor of the simpler, more conservative
rule (nothing applies until reviewed) — partial-apply of one Terraform
root module invites a confusing half-built state to review in the morning
rather than a clean plan. If this is wrong, it's cheap to reverse: review
`platform/infra/environments/core/tfplan-summary.md` in the morning and
apply.

**How to reverse if you disagree**: nothing to undo — no resources were
created. Just run `terraform apply` yourself once you've reviewed the
plan, or tell me to and I will.
