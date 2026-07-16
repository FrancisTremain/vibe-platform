# modules/app-blue-green — Phase 2

Reusable module: one `environments/apps/<name>/main.tf` calling this
module + `terraform apply` onboards a new app onto the shared platform.

## Usage

```hcl
module "app" {
  source = "../../../modules/app-blue-green"

  app_name        = "widget-tracker"
  container_image = "<account-id>.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-widget-tracker:latest"

  listener_rule_priority_base = 10 # next app uses 20, then 30, ...

  # From platform-core's SSM outputs (/platform/*) — look these up in the
  # caller, not inside this module.
  vpc_id                       = data.aws_ssm_parameter.vpc_id.value
  private_subnet_ids           = split(",", data.aws_ssm_parameter.private_subnet_ids.value)
  ecs_cluster_arn               = data.aws_ssm_parameter.ecs_cluster_arn.value
  alb_security_group_id        = data.aws_ssm_parameter.alb_security_group_id.value
  alb_https_listener_arn       = data.aws_ssm_parameter.alb_https_listener_arn.value
  ecs_task_execution_role_arn  = data.aws_ssm_parameter.ecs_task_execution_role_arn.value
  domain_name                   = data.aws_ssm_parameter.domain_name.value
  governor_table_name           = data.aws_ssm_parameter.governor_table_name.value
  parked_tasks_table_name       = data.aws_ssm_parameter.parked_tasks_table_name.value

  egress_proxy_security_group_id  = data.aws_ssm_parameter.egress_proxy_security_group_id.value
  vpc_endpoints_security_group_id = data.aws_ssm_parameter.vpc_endpoints_security_group_id.value

  # Phase 5/9.1 — pass these once they're built, leave null until then
  # (the module applies cleanly either way):
  # log_subscription_destination_arn = data.aws_ssm_parameter.log_kickoff_lambda_arn.value
  # internal_auth_lambda_arn         = data.aws_ssm_parameter.internal_auth_mint_lambda_arn.value
}
```

## Known gaps (see NOTES.md)

- Per-app **network** isolation (Phase 9.9) is done for the task security
  group: egress is scoped to exactly the egress-proxy SG (port 3128) and
  the VPC-endpoints SG (port 443), no `0.0.0.0/0` remains. What's still
  open is the platform-wide ABAC *deny* layer (see NOTES.md item 2) and
  the `listener_rule_priority_base` collision-avoidance registry (item 3).
- Phase 5 (log-triggered agent kickoff) and Phase 9.1 (internal-auth token
  Lambda) now both exist in `environments/core` — pass their SSM-published
  ARNs in as shown above. Real end-to-end use is still gated on the open
  questions each carries (Haiku injection check, fix-agent image, WAF/KMS
  verification gap).
