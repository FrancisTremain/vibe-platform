terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_ecr_repository" "this" {
  name                 = "dark-factory-${var.app_name}"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    app_name = var.app_name
  }
}

resource "aws_security_group" "task" {
  name        = "dark-factory-${var.app_name}"
  description = "App task SG: inbound from the shared ALB only, no direct internet ingress"
  vpc_id      = var.vpc_id

  ingress {
    description     = "From the shared ALB"
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  # Phase 9.9: scoped to exactly the two things a task legitimately needs
  # outbound — the egress proxy (the app's own HTTP_PROXY-routed calls)
  # and the platform's interface endpoints (ECR/logs, needed for the
  # container lifecycle itself). No 0.0.0.0/0 egress at all.
  egress {
    description     = "To the egress proxy (HTTP_PROXY target)"
    from_port       = 3128
    to_port         = 3128
    protocol        = "tcp"
    security_groups = [var.egress_proxy_security_group_id]
  }

  egress {
    description     = "To platform interface endpoints (ECR pull, log delivery)"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [var.vpc_endpoints_security_group_id]
  }

  tags = {
    Name     = "dark-factory-${var.app_name}"
    app_name = var.app_name
  }
}

resource "aws_ecs_task_definition" "this" {
  family                   = "dark-factory-${var.app_name}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = var.ecs_task_execution_role_arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name      = var.app_name
      image     = var.container_image
      essential = true
      portMappings = [
        { containerPort = var.container_port, protocol = "tcp" }
      ]
      environment = [
        { name = "HTTP_PROXY", value = "http://egress-proxy.dark-factory.internal:3128" },
        { name = "HTTPS_PROXY", value = "http://egress-proxy.dark-factory.internal:3128" },
        { name = "APP_NAME", value = var.app_name },
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.this.name
          "awslogs-region"        = data.aws_region.current.name
          "awslogs-stream-prefix" = var.app_name
        }
      }
    }
  ])

  # CodeDeploy manages which target group is "PRIMARY" — Terraform owns
  # the task definition's *content*, CodeDeploy owns which revision is
  # live. Re-applying this resource creates a new revision; it does not
  # by itself trigger a deploy (see codedeploy.tf).
  lifecycle {
    ignore_changes = [container_definitions]
  }

  tags = {
    app_name = var.app_name
  }
}

resource "aws_ecs_service" "this" {
  name            = var.app_name
  cluster         = var.ecs_cluster_arn
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = 2

  deployment_controller {
    type = "CODE_DEPLOY"
  }

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.blue.arn
    container_name   = var.app_name
    container_port   = var.container_port
  }

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 4
    base              = 0
  }

  capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
    base              = 1
  }

  lifecycle {
    ignore_changes = [task_definition, load_balancer]
  }

  tags = {
    app_name = var.app_name
  }
}

data "aws_region" "current" {}
