resource "aws_cloudwatch_log_group" "this" {
  name              = "/dark-factory/${var.app_name}"
  retention_in_days = 14

  tags = {
    app_name = var.app_name
  }
}

# Phase 5 (log-triggered agent kickoff) isn't built yet — see
# platform/knowledge/open-questions/phase5-log-kickoff.md. This filter is
# wired conditionally so the module still applies cleanly without it.
resource "aws_cloudwatch_log_subscription_filter" "error_kickoff" {
  count           = var.log_subscription_destination_arn == null ? 0 : 1
  name            = "dark-factory-${var.app_name}-errors"
  log_group_name  = aws_cloudwatch_log_group.this.name
  filter_pattern  = "?ERROR ?Exception ?exception"
  destination_arn = var.log_subscription_destination_arn
}
