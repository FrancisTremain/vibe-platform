# Open gaps in this module (as of 2026-07-17)

Per the bootstrap CLAUDE.md rule ("if you find yourself trying to make a
check pass without the underlying goal being genuinely true, stop and
write a note here instead") — nothing here was blocking, so the module
was written and validated, but these are real, known-incomplete pieces:

1. **Task security group egress is `0.0.0.0/0`**, not scoped to the
   egress-proxy SG + VPC-endpoint SG. Phase 9.9 asks for default-deny
   network isolation independent of IAM. Needs `environments/core` to
   publish the egress-proxy and VPC-endpoint security group IDs via SSM
   (only the egress-proxy one currently is —
   `/platform/egress-proxy/security-group-id`), then this module's
   `aws_security_group.task` egress rule needs to reference those SG IDs
   instead of a CIDR block.
2. **No cross-app deny is explicit** — nothing here stops app A's task
   role from being granted access to app B's resources by a future
   Terraform change; the ABAC conditions only scope what THIS role gets,
   they don't add a platform-wide guardrail like
   `platform/infra/bootstrap/iam-deny-policy.tf` does for the CI role. A
   parallel tag-deny policy scoped to `aws:PrincipalTag/app_name` vs
   `aws:ResourceTag/app_name` (the doc's actual Phase 9.9 ask) would be
   the completed version — this module gives each app its own
   thoughtfully-scoped permissions, but doesn't yet add the
   belt-and-suspenders deny layer bootstrap's guardrail does at the
   platform level.
3. **`listener_rule_priority_base` collision is manual.** Nothing
   enforces uniqueness across apps sharing the listener — each app's
   `environments/apps/<name>/main.tf` picking its own base is a
   convention, not a guarantee. A small registry (SSM parameter listing
   allocated bases, checked before apply) would close this; not built
   yet since it only matters once there are 2+ apps.
