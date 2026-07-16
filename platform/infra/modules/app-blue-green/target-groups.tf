resource "aws_lb_target_group" "blue" {
  name        = "df-${var.app_name}-blue"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 15
    timeout             = 5
  }

  tags = {
    app_name = var.app_name
    slot     = "blue"
  }
}

resource "aws_lb_target_group" "green" {
  name        = "df-${var.app_name}-green"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 15
    timeout             = 5
  }

  tags = {
    app_name = var.app_name
    slot     = "green"
  }
}
