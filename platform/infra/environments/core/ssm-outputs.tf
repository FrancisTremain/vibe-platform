# Published outputs. Per the doc's repo-topology rule, platform-governance
# and every app repo reference platform-core exclusively through these
# /platform/* SSM parameters — never raw Terraform remote state.

locals {
  ssm_outputs = {
    "/platform/vpc/id"                          = aws_vpc.this.id
    "/platform/vpc/private-subnet-ids"          = join(",", aws_subnet.private[*].id)
    "/platform/vpc/public-subnet-ids"           = join(",", aws_subnet.public[*].id)
    "/platform/alb/arn"                         = aws_lb.this.arn
    "/platform/alb/https-listener-arn"          = aws_lb_listener.https.arn
    "/platform/alb/dns-name"                    = aws_lb.this.dns_name
    "/platform/alb/security-group-id"           = aws_security_group.alb.id
    "/platform/ecs/cluster-id"                  = aws_ecs_cluster.this.id
    "/platform/ecs/cluster-arn"                 = aws_ecs_cluster.this.arn
    "/platform/ecs/task-execution-role-arn"     = aws_iam_role.ecs_task_execution.arn
    "/platform/egress-proxy/security-group-id"  = aws_security_group.egress_proxy.id
    "/platform/vpc-endpoints/security-group-id" = aws_security_group.vpc_endpoints.id
    "/platform/egress-proxy/dns-name"           = "egress-proxy.${aws_service_discovery_private_dns_namespace.this.name}"
    "/platform/egress-proxy/denied-alarm-name"  = aws_cloudwatch_metric_alarm.denied_domain.alarm_name
    "/platform/egress-proxy/denied-alarm-arn"   = aws_cloudwatch_metric_alarm.denied_domain.arn
    "/platform/codeartifact/domain"             = aws_codeartifact_domain.platform.domain
    "/platform/codeartifact/npm-repo"           = aws_codeartifact_repository.npm_upstream.repository
    "/platform/codeartifact/pypi-repo"          = aws_codeartifact_repository.pypi_upstream.repository
    "/platform/dynamodb/governor-table"         = aws_dynamodb_table.governor.name
    "/platform/dynamodb/parked-tasks-table"     = aws_dynamodb_table.parked_tasks.name
    "/platform/route53/zone-id"                 = local.zone_id
    "/platform/acm/certificate-arn"             = aws_acm_certificate_validation.this.certificate_arn
    "/platform/internal-auth/mint-lambda-arn"   = aws_lambda_function.internal_auth_mint.arn
    "/platform/internal-auth/verify-lambda-arn" = aws_lambda_function.internal_auth_verify.arn
    "/platform/internal-auth/kms-key-arn"       = aws_kms_key.internal_auth.arn
  }
}

resource "aws_ssm_parameter" "outputs" {
  for_each = local.ssm_outputs

  name  = each.key
  type  = "String"
  value = each.value
}
