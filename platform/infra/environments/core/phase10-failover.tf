# Phase 10: failover between the blue/green egress-proxy services defined
# in egress-proxy.tf. The doc's own framing: "private resources can't be
# probed directly" — Route53 can't reach into the VPC to health-check the
# proxy's actual port, so the health check watches a CloudWatch alarm
# (which watches ECS's own view of blue's running-task count) instead of
# the endpoint itself.
#
# HONESTY NOTE: this is written and terraform-validates, but its runtime
# behavior (does the CLOUDWATCH_METRIC health check actually flip
# correctly, does failover routing resolve within the expected window)
# has NOT been verified against real AWS — this repo hasn't applied
# anything since the Phase 0 bootstrap. The doc's own suggested
# verification ("stop blue's task, confirm DNS resolves to green within
# the health check's failure threshold") should be run for real before
# trusting this. See
# platform/knowledge/assumptions/2026-07-17-phase10-failover-unverified.md.

resource "aws_cloudwatch_metric_alarm" "egress_proxy_blue_unhealthy" {
  alarm_name  = "dark-factory-egress-proxy-blue-unhealthy"
  namespace   = "ECS/ContainerInsights"
  metric_name = "RunningTaskCount"
  dimensions = {
    ClusterName = aws_ecs_cluster.this.name
    ServiceName = aws_ecs_service.egress_proxy[0].name # index 0 = blue
  }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  # Fail closed: if we can't tell, treat it as unhealthy and fail over —
  # an unnecessary failover to green is far cheaper than silently staying
  # on a blue we've lost visibility into.
  treat_missing_data = "breaching"
  alarm_description  = "Blue egress-proxy has no running tasks. Feeds the Route53 failover health check below."
}

resource "aws_route53_health_check" "egress_proxy_blue" {
  type                            = "CLOUDWATCH_METRIC"
  cloudwatch_alarm_name           = aws_cloudwatch_metric_alarm.egress_proxy_blue_unhealthy.alarm_name
  cloudwatch_alarm_region         = var.aws_region
  insufficient_data_health_status = "Unhealthy" # fail closed, same reasoning as treat_missing_data above

  tags = {
    Name = "dark-factory-egress-proxy-blue"
  }
}

# The name apps actually use via HTTP_PROXY
# ("egress-proxy.dark-factory.internal:3128", see ssm-outputs.tf's
# egress-proxy/dns-name value) — added directly into Cloud Map's
# namespace hosted zone, separate from the per-slot
# "egress-proxy-blue"/"egress-proxy-green" names Cloud Map manages
# automatically.
resource "aws_route53_record" "egress_proxy_primary" {
  zone_id         = aws_service_discovery_private_dns_namespace.this.hosted_zone
  name            = "egress-proxy.${aws_service_discovery_private_dns_namespace.this.name}"
  type            = "CNAME"
  ttl             = 10
  records         = ["egress-proxy-blue.${aws_service_discovery_private_dns_namespace.this.name}"]
  set_identifier  = "blue"
  health_check_id = aws_route53_health_check.egress_proxy_blue.id

  failover_routing_policy {
    type = "PRIMARY"
  }
}

resource "aws_route53_record" "egress_proxy_secondary" {
  zone_id        = aws_service_discovery_private_dns_namespace.this.hosted_zone
  name           = "egress-proxy.${aws_service_discovery_private_dns_namespace.this.name}"
  type           = "CNAME"
  ttl            = 10
  records        = ["egress-proxy-green.${aws_service_discovery_private_dns_namespace.this.name}"]
  set_identifier = "green"

  failover_routing_policy {
    type = "SECONDARY"
  }
}

# --- CI gate (doc's own design): while failed over, block terraform
# apply on this repo until blue recovers, so nothing changes about the
# degraded component mid-incident. Reuses the same "write a flag to SSM,
# CI checks it" pattern as 9.4's checkov/tfsec gate. ---
#
# NOT WIRED UP: writing this flag requires something (an EventBridge rule
# on the alarm's state change, invoking a small Lambda that writes to
# SSM) that doesn't exist yet, and the CI-side check
# (.github/workflows/ci.yml reading this flag before allowing apply)
# isn't added either. Both are mechanical follow-ups once the failover
# above is verified for real — see
# platform/knowledge/open-questions/phase10-ci-gate.md.
resource "aws_ssm_parameter" "failover_state_placeholder" {
  name  = "/platform/egress-proxy/failover-state"
  type  = "String"
  value = "nominal" # never updated automatically yet — see the note above
}
