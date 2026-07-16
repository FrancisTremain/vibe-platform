# Open gaps in this module (as of 2026-07-17)

Per the bootstrap CLAUDE.md rule ("if you find yourself trying to make a
check pass without the underlying goal being genuinely true, stop and
write a note here instead") — nothing here was blocking, so the module
was written and validated, but these are real, known-incomplete pieces:

1. ~~Task security group egress is `0.0.0.0/0`~~ — **fixed 2026-07-17**:
   `aws_security_group.task` now has two scoped egress rules (port 3128
   to `var.egress_proxy_security_group_id`, port 443 to
   `var.vpc_endpoints_security_group_id`), both required inputs sourced
   from `environments/core`'s SSM outputs. No `0.0.0.0/0` egress remains
   on this module's resources.
2. ~~No cross-app deny is explicit~~ — **fixed 2026-07-17**:
   `aws_iam_role_policy.task_abac_deny_guardrail` denies ECS/ECR/logs
   actions whenever the resource's `app_name` tag doesn't match the
   calling role's own `app_name` tag (`aws:ResourceTag/app_name` vs
   `${aws:PrincipalTag/app_name}` — verified the policy-variable escaping
   renders literally, not Terraform-interpolated, via a scratch
   `terraform apply` with credential validation skipped). `*IfExists`
   means the shared, untagged governor/parked_tasks tables are unaffected
   — those are scoped by `dynamodb:LeadingKeys` instead, a separate
   mechanism this guardrail doesn't need to touch.
3. **`listener_rule_priority_base` collision is manual.** Nothing
   enforces uniqueness across apps sharing the listener — each app's
   `environments/apps/<name>/main.tf` picking its own base is a
   convention, not a guarantee. A small registry (SSM parameter listing
   allocated bases, checked before apply) would close this; not built
   yet since it only matters once there are 2+ apps.
