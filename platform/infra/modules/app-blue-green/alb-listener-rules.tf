# Two rule types per app, both host-matched to this app's subdomain:
#
# 1. Default (priority base): normal traffic, forwarded to whichever
#    target group CodeDeploy currently has live. Terraform sets it to
#    "blue" at creation and then ignores it — CodeDeploy flips this
#    listener rule's target group directly as part of every blue/green
#    deployment (see codedeploy.tf), same reasoning as the ECS service's
#    ignore_changes on load_balancer.
#
# 2. Force-target (priority base+1, base+2): requires the X-Force-Target
#    header naming this app's blue or green slot explicitly. WAF (in
#    platform-governance, Phase 9.1) is what actually validates the
#    accompanying X-Internal-Auth token before traffic reaches here — this
#    rule only encodes the routing, not the auth check itself.

resource "aws_lb_listener_rule" "default" {
  listener_arn = var.alb_https_listener_arn
  priority     = var.listener_rule_priority_base

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.blue.arn
  }

  condition {
    host_header {
      values = ["${var.app_name}.${var.domain_name}"]
    }
  }

  lifecycle {
    ignore_changes = [action]
  }

  tags = {
    app_name = var.app_name
  }
}

resource "aws_lb_listener_rule" "force_blue" {
  listener_arn = var.alb_https_listener_arn
  priority     = var.listener_rule_priority_base + 1

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.blue.arn
  }

  condition {
    host_header {
      values = ["${var.app_name}.${var.domain_name}"]
    }
  }

  condition {
    http_header {
      http_header_name = "X-Force-Target"
      values           = ["${var.app_name}:blue"]
    }
  }

  tags = {
    app_name = var.app_name
  }
}

resource "aws_lb_listener_rule" "force_green" {
  listener_arn = var.alb_https_listener_arn
  priority     = var.listener_rule_priority_base + 2

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.green.arn
  }

  condition {
    host_header {
      values = ["${var.app_name}.${var.domain_name}"]
    }
  }

  condition {
    http_header {
      http_header_name = "X-Force-Target"
      values           = ["${var.app_name}:green"]
    }
  }

  tags = {
    app_name = var.app_name
  }
}
