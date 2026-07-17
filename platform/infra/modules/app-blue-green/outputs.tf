output "ecr_repository_url" {
  value = aws_ecr_repository.this.repository_url
}

output "task_role_arn" {
  value = aws_iam_role.task.arn
}

output "log_group_name" {
  value = aws_cloudwatch_log_group.this.name
}

output "url" {
  value = "https://${var.app_name}.${var.domain_name}"
}
