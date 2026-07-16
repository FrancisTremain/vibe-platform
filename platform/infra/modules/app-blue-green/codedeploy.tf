# Canary weighting and bake time use CodeDeploy's native TimeBasedCanary
# traffic-routing config — this is what the doc means by "use CodeDeploy's
# native rollback, don't build custom rollback logic," extended to canary
# shifting too, rather than hand-rolling weighted ALB forward actions.

resource "aws_codedeploy_app" "this" {
  name             = "dark-factory-${var.app_name}"
  compute_platform = "ECS"
}

resource "aws_iam_role" "codedeploy" {
  name = "dark-factory-${var.app_name}-codedeploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "codedeploy.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    app_name = var.app_name
  }
}

resource "aws_iam_role_policy_attachment" "codedeploy" {
  role       = aws_iam_role.codedeploy.name
  policy_arn = "arn:aws:iam::aws:policy/AWSCodeDeployRoleForECS"
}

resource "aws_codedeploy_deployment_group" "this" {
  app_name               = aws_codedeploy_app.this.name
  deployment_group_name  = var.app_name
  service_role_arn       = aws_iam_role.codedeploy.arn
  deployment_config_name = aws_codedeploy_deployment_config.canary.deployment_config_name

  ecs_service {
    cluster_name = split("/", var.ecs_cluster_arn)[1]
    service_name = aws_ecs_service.this.name
  }

  deployment_style {
    deployment_type   = "BLUE_GREEN"
    deployment_option = "WITH_TRAFFIC_CONTROL"
  }

  blue_green_deployment_config {
    deployment_ready_option {
      action_on_timeout = "CONTINUE_DEPLOYMENT"
    }

    terminate_blue_instances_on_deployment_success {
      action                           = "TERMINATE"
      termination_wait_time_in_minutes = var.canary_config.bake_minutes
    }
  }

  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE", "DEPLOYMENT_STOP_ON_ALARM"]
  }

  alarm_configuration {
    enabled = true
    alarms  = [aws_cloudwatch_metric_alarm.error_rate.alarm_name, aws_cloudwatch_metric_alarm.latency.alarm_name]
  }

  load_balancer_info {
    target_group_pair_info {
      prod_traffic_route {
        listener_arns = [var.alb_https_listener_arn]
      }

      target_group {
        name = aws_lb_target_group.blue.name
      }

      target_group {
        name = aws_lb_target_group.green.name
      }
    }
  }
}

# CodeDeploy's ECSCanary<X>Percent<Y>Minutes deployment configs are
# account-level and pre-defined only for specific values AWS ships. A
# custom percentage/duration (this app's canary_config) needs its own
# named config — created here so var.canary_config can be arbitrary,
# not limited to AWS's presets.
resource "aws_codedeploy_deployment_config" "canary" {
  deployment_config_name = "dark-factory-${var.app_name}-canary"
  compute_platform       = "ECS"

  traffic_routing_config {
    type = "TimeBasedCanary"

    time_based_canary {
      interval   = var.canary_config.bake_minutes
      percentage = var.canary_config.weight_percent
    }
  }
}
