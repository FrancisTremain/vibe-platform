variable "app_name" {
  description = "Short app identifier, e.g. \"widget-tracker\". Used in every resource name and as the ABAC app_name tag."
  type        = string
}

variable "container_image" {
  description = "Full image URI (including tag) for the initial task definition. Subsequent deploys go through CodeDeploy, not a Terraform re-apply."
  type        = string
}

variable "container_port" {
  description = "Port the app container listens on."
  type        = number
  default     = 8080
}

variable "cpu" {
  type    = number
  default = 256
}

variable "memory" {
  type    = number
  default = 512
}

variable "severity_tags" {
  description = "Map for CloudWatch alarms, e.g. { data_write = true } to select the 10-15min bake profile."
  type        = map(string)
  default     = {}
}

variable "canary_config" {
  type = object({
    weight_percent            = number
    bake_minutes              = number
    error_rate_threshold_pct  = number
    p99_latency_threshold_ms  = number
    alarm_evaluation_periods  = optional(number, 3)
    alarm_datapoints_to_alarm = optional(number, 2)
  })

  default = {
    weight_percent            = 10
    bake_minutes              = 5
    error_rate_threshold_pct  = 5
    p99_latency_threshold_ms  = 1000
    alarm_evaluation_periods  = 3
    alarm_datapoints_to_alarm = 2
  }
}

variable "log_subscription_destination_arn" {
  description = "Lambda ARN for the Phase 5 log-triggered-agent-kickoff subscription filter. Null until that Lambda exists — see platform/knowledge/open-questions/phase5-log-kickoff.md."
  type        = string
  default     = null
}

# --- Values read from platform-core via SSM (Phase 1), passed in by the
# caller (environments/apps/<name>/main.tf) rather than looked up inside
# this module, so the module stays testable without a real SSM lookup. ---

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "ecs_cluster_arn" {
  type = string
}

variable "alb_security_group_id" {
  type = string
}

variable "egress_proxy_security_group_id" {
  description = "From /platform/egress-proxy/security-group-id — scopes the task SG's egress instead of 0.0.0.0/0 (Phase 9.9)."
  type        = string
}

variable "vpc_endpoints_security_group_id" {
  description = "From /platform/vpc-endpoints/security-group-id — scopes the task SG's egress for ECR/logs access (Phase 9.9)."
  type        = string
}

variable "alb_https_listener_arn" {
  type = string
}

variable "ecs_task_execution_role_arn" {
  type = string
}

variable "domain_name" {
  description = "Platform root domain — this app is served at \"<app_name>.<domain_name>\"."
  type        = string
}

variable "governor_table_name" {
  type = string
}

variable "parked_tasks_table_name" {
  type = string
}

variable "listener_rule_priority_base" {
  description = <<-EOT
    Base priority for this app's ALB listener rules on the shared listener
    (consumes base, base+1, base+2). Caller (environments/apps/<name>/main.tf)
    must keep these unique across every app sharing the listener — Terraform
    can't allocate this automatically across independent app state files.
    Convention: leave gaps of 10 per app (10, 20, 30, ...) so a later app
    can insert host-specific overrides between others if ever needed.
  EOT
  type        = number
}

variable "internal_auth_lambda_arn" {
  description = "Phase 9.1 KMS-signed token minter — null until that Lambda exists. See platform/knowledge/open-questions/phase9-1-internal-auth.md."
  type        = string
  default     = null
}
