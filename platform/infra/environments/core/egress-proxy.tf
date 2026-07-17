# The platform's only egress path for private-subnet tasks' *application*
# traffic (github.com, api.anthropic.com, ...). Runs in a public subnet
# with its own public IP — this is the NAT-Gateway replacement per the
# doc's cost design. See vpc.tf for why AWS-API traffic (ECR/logs) takes a
# different path (interface endpoints) instead of going through this.

resource "aws_ecr_repository" "egress_proxy" {
  name                 = "dark-factory-egress-proxy"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "local_file" "squid_conf" {
  filename = "${path.module}/proxy/squid.conf"
  content = templatefile("${path.module}/proxy/squid.conf.tftpl", {
    domains = var.egress_allowlist_domains
  })
}

# Image build/push is a `make` target (Phase 7 CI parity), not something
# Terraform does itself — see /Makefile `proxy-image`. This root module
# only provisions the repo and the service that runs whatever's tagged
# `:latest` in it.

resource "aws_security_group" "egress_proxy" {
  name        = "dark-factory-egress-proxy"
  description = "Squid egress proxy: inbound 3128 from private subnets only, outbound 443/80 to the internet"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "Squid from private subnets"
    from_port   = 3128
    to_port     = 3128
    protocol    = "tcp"
    cidr_blocks = aws_subnet.private[*].cidr_block
  }

  egress {
    description = "HTTPS out to the (allowlisted-by-Squid) internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "HTTP out, redirected to HTTPS by most allowlisted hosts"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "dark-factory-egress-proxy"
  }
}

resource "aws_cloudwatch_log_group" "egress_proxy" {
  name              = "/dark-factory/egress-proxy"
  retention_in_days = 14
}

# Phase 10: blue (index 0) + green (index 1), one per AZ (var.az_count
# must be >= 2 for this to be meaningful — it is, per variables.tf's
# default). See phase10-failover.tf for the health check + DNS failover
# wiring on top of these two services. Each gets its own Cloud
# Map-registered hostname; phase10-failover.tf adds the plain
# "egress-proxy.dark-factory.internal" name apps actually use, failing
# over between the two.
locals {
  proxy_slots = ["blue", "green"]
}

resource "aws_ecs_task_definition" "egress_proxy" {
  count                    = length(local.proxy_slots)
  family                   = "dark-factory-egress-proxy-${local.proxy_slots[count.index]}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    {
      name      = "squid"
      image     = "${aws_ecr_repository.egress_proxy.repository_url}:latest"
      essential = true
      portMappings = [
        { containerPort = 3128, protocol = "tcp" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.egress_proxy.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "squid-${local.proxy_slots[count.index]}"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "egress_proxy" {
  count           = length(local.proxy_slots)
  name            = "egress-proxy-${local.proxy_slots[count.index]}"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.egress_proxy[count.index].arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = [aws_subnet.public[count.index].id]
    security_groups  = [aws_security_group.egress_proxy.id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn = aws_service_discovery_service.egress_proxy[count.index].arn
  }
}

# Private DNS namespace. phase10-failover.tf adds the top-level
# "egress-proxy.dark-factory.internal" record directly into this
# namespace's hosted zone; the per-slot names below
# ("egress-proxy-blue"/"egress-proxy-green") are separate names Cloud Map
# manages automatically as each service's tasks are replaced.
resource "aws_service_discovery_private_dns_namespace" "this" {
  name = "dark-factory.internal"
  vpc  = aws_vpc.this.id
}

resource "aws_service_discovery_service" "egress_proxy" {
  count = length(local.proxy_slots)
  name  = "egress-proxy-${local.proxy_slots[count.index]}"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.this.id
    dns_records {
      ttl  = 10
      type = "A"
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

# --- Denied-domain -> escalation hook (Phase 3) ---
# Phase 3 (platform/governance) creates the actual SQS escalation queue
# and, in its own apply, adds itself as this rule's target by reading
# denied_domain_rule_name from SSM. Kept as two separate applies
# deliberately — cross-repo wiring goes through SSM, never raw remote
# state, per the doc's repo-topology rule.

resource "aws_cloudwatch_log_metric_filter" "denied_domain" {
  name           = "dark-factory-egress-denied"
  log_group_name = aws_cloudwatch_log_group.egress_proxy.name
  pattern        = "TCP_DENIED"

  metric_transformation {
    name      = "EgressDenied"
    namespace = "DarkFactory"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "denied_domain" {
  alarm_name          = "dark-factory-egress-denied"
  namespace           = "DarkFactory"
  metric_name         = aws_cloudwatch_log_metric_filter.denied_domain.metric_transformation[0].name
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_description   = "A task tried to reach a domain outside the egress allowlist. Feeds the Phase 3 escalation chain once platform/governance attaches an action."
}
