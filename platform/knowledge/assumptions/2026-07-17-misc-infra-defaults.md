---
status: resolved
confidence: medium
times_cited: 0
occurred_at: 2026-07-17
last_reinforced_at: 2026-07-17
evidence: [platform/infra/environments/core, platform/infra/modules/app-blue-green]
---

# Batch of small, reversible infra defaults picked while building Phase 1/2

Each cheap to change later; grouped here rather than one file each per
`platform/knowledge/CONTRIBUTING.md`'s guidance.

- **VPC CIDR** `10.0.0.0/16`, 2 AZs, `/24` subnets (public: `.0`/`.1`,
  private: `.10`/`.11`). No collision concerns since this is a fresh
  account with no existing VPCs to peer with.
- **Health check path** `/health` on both blue/green target groups in
  `modules/app-blue-green`. Every app must expose this or override it —
  not yet exposed as a module variable, since no real app exists yet to
  confirm the convention works. Revisit when onboarding the first real
  app.
- **CloudWatch Logs retention**: 14 days everywhere (doc said "7-14 day
  retention" for Phase 2's per-app log groups — picked the upper end;
  applied the same to the egress-proxy log group in Phase 1 for
  consistency, which the doc didn't specify a number for).
- **ECS capacity provider mix**: 80% FARGATE_SPOT / 20% FARGATE (weight
  4:1, base 1 on FARGATE) cluster-wide default, and the same ratio
  per-app in `modules/app-blue-green`. Doc says "Fargate Spot over EC2"
  but doesn't give a ratio — chose to keep 1 guaranteed on-demand task as
  a floor rather than 100% Spot, so a Spot interruption can't take an app
  fully down.
- **`parked_tasks` table gets a GSI** (`by-app`, hash key `app_id`) not
  explicitly listed in the doc's attribute list — needed for the resume
  dispatcher to query "all parked tasks for app X" without a full table
  scan. Doc's own Phase 4 step 5 ("multiple parked tasks drain in
  priority order") implies exactly this access pattern.
- **ALB TLS policy**: `ELBSecurityPolicy-TLS13-1-2-2021-06` (modern,
  TLS1.2 floor with TLS1.3 support) — doc just says "HTTPS only," didn't
  pick a policy.
- **ECR image tag mutability**: `IMMUTABLE` for per-app repos (forces a
  new tag per build, which is what you want for blue/green + rollback
  correctness), `MUTABLE` for the egress-proxy repo (small internal image,
  rebuilt in place, no deploy-tracking need).
- **`environments/apps/_example`** as the copy-this-directory onboarding
  template, rather than a `terraform.tfvars.example` + generator script.
  Simpler, matches the doc's own "add
  `environments/apps/<name>/main.tf` calling this module" instruction
  literally.
