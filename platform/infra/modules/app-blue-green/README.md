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
}
```

## Known gaps (see NOTES.md)

- Per-app **network** isolation (Phase 9.9's "each app gets its own
  security group permitting traffic only to/from the shared ALB and the
  egress proxy") is only half done: the task security group's ingress is
  correctly scoped to the ALB's SG, but egress is still `0.0.0.0/0`
  instead of scoped to the egress-proxy SG + VPC-endpoint SG specifically.
  Left open because doing it right needs those SG IDs threaded through
  from `environments/core`'s SSM outputs, which isn't wired yet.
- Phase 5 (log-triggered agent kickoff) and Phase 9.1 (internal-auth token
  Lambda) don't exist yet — both accept a `null`-default variable so the
  module applies cleanly without them and picks them up once built. See
  `platform/knowledge/open-questions/`.
