---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/environments/core]
---

# What domain does the platform live under?

Phase 1 needs a real domain (`<app>.yourdomain.com` per the build doc) to:
- request a DNS-validated ACM certificate
- create/confirm the Route53 hosted zone
- configure the ALB's HTTPS listener and host-based routing rules

**Blocked without this**: the ALB/ACM/Route53 portion of
`environments/core` can be written and `terraform validate`'d with a
placeholder variable, but not planned/applied for real — ACM will not
issue a cert for a domain that doesn't resolve to a zone you control.

**What I did instead**: wrote `environments/core` with `domain_name` as a
required variable (no default), so it fails loudly rather than silently
picking something. Everything else in Phase 1 (VPC, ECS cluster, ECR,
DynamoDB tables, SSM params, CodeArtifact, egress proxy) doesn't depend on
this and is ready to review independently.

**Needs from you**: the domain (and whether the hosted zone already exists
in Route53 or needs creating — the doc says "via Route53 if the hosted
zone doesn't already exist").
