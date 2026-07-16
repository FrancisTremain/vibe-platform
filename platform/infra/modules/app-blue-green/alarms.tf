# Bake-gating alarms CodeDeploy watches during every canary deployment
# (see codedeploy.tf's alarm_configuration). Combine blue+green target
# groups via metric math since CodeDeploy shifts traffic between them
# mid-deployment — an alarm scoped to only one slot would miss traffic
# that's already moved to the other.

resource "aws_cloudwatch_metric_alarm" "error_rate" {
  alarm_name          = "dark-factory-${var.app_name}-error-rate"
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.canary_config.error_rate_threshold_pct
  evaluation_periods  = var.canary_config.alarm_evaluation_periods
  datapoints_to_alarm = var.canary_config.alarm_datapoints_to_alarm
  treat_missing_data  = "notBreaching"
  alarm_description   = "5xx rate across blue+green target groups exceeded ${var.canary_config.error_rate_threshold_pct} pct, feeds CodeDeploy auto-rollback."

  metric_query {
    id          = "error_pct"
    expression  = "100 * (errors_blue + errors_green) / (requests_blue + requests_green + 0.001)"
    label       = "Error rate %"
    return_data = true
  }

  metric_query {
    id = "errors_blue"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 60
      stat        = "Sum"
      dimensions = {
        TargetGroup = aws_lb_target_group.blue.arn_suffix
      }
    }
  }

  metric_query {
    id = "errors_green"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "HTTPCode_Target_5XX_Count"
      period      = 60
      stat        = "Sum"
      dimensions = {
        TargetGroup = aws_lb_target_group.green.arn_suffix
      }
    }
  }

  metric_query {
    id = "requests_blue"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      period      = 60
      stat        = "Sum"
      dimensions = {
        TargetGroup = aws_lb_target_group.blue.arn_suffix
      }
    }
  }

  metric_query {
    id = "requests_green"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "RequestCount"
      period      = 60
      stat        = "Sum"
      dimensions = {
        TargetGroup = aws_lb_target_group.green.arn_suffix
      }
    }
  }

  tags = {
    app_name = var.app_name
  }
}

resource "aws_cloudwatch_metric_alarm" "latency" {
  alarm_name          = "dark-factory-${var.app_name}-p99-latency"
  comparison_operator = "GreaterThanThreshold"
  threshold           = var.canary_config.p99_latency_threshold_ms / 1000
  evaluation_periods  = var.canary_config.alarm_evaluation_periods
  datapoints_to_alarm = var.canary_config.alarm_datapoints_to_alarm
  treat_missing_data  = "notBreaching"
  alarm_description   = "p99 latency across blue+green exceeded ${var.canary_config.p99_latency_threshold_ms}ms, feeds CodeDeploy auto-rollback."

  metric_query {
    id          = "p99_max"
    expression  = "MAX([p99_blue, p99_green])"
    label       = "p99 latency (s)"
    return_data = true
  }

  metric_query {
    id = "p99_blue"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "TargetResponseTime"
      period      = 60
      stat        = "p99"
      dimensions = {
        TargetGroup = aws_lb_target_group.blue.arn_suffix
      }
    }
  }

  metric_query {
    id = "p99_green"
    metric {
      namespace   = "AWS/ApplicationELB"
      metric_name = "TargetResponseTime"
      period      = 60
      stat        = "p99"
      dimensions = {
        TargetGroup = aws_lb_target_group.green.arn_suffix
      }
    }
  }

  tags = {
    app_name = var.app_name
  }
}
