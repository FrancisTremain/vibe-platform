# Per-app task role, ABAC-scoped by app_name — this is Phase 9.9 pulled
# forward into Phase 2 rather than left as a later retrofit, since a task
# role with no isolation at all would be a meaningfully worse starting
# point than an imperfect one. See NOTES.md for what's still missing
# (network isolation via per-app security groups referencing each other is
# NOT yet done — see the task security group's egress comment in main.tf).

resource "aws_iam_role" "task" {
  name = "dark-factory-${var.app_name}-task"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    app_name = var.app_name
  }
}

data "aws_iam_policy_document" "task" {
  # SSM: only this app's namespace, plus read-only on published platform
  # outputs.
  statement {
    sid       = "OwnSsmNamespace"
    effect    = "Allow"
    actions   = ["ssm:GetParameter", "ssm:GetParametersByPath", "ssm:PutParameter"]
    resources = ["arn:aws:ssm:*:*:parameter/apps/${var.app_name}/*"]
  }

  statement {
    sid       = "ReadPlatformOutputs"
    effect    = "Allow"
    actions   = ["ssm:GetParameter", "ssm:GetParametersByPath"]
    resources = ["arn:aws:ssm:*:*:parameter/platform/*"]
  }

  # DynamoDB: governor + parked_tasks tables, but only items whose leading
  # key starts with this app's name.
  statement {
    sid     = "OwnGovernorAndParkedTasksItems"
    effect  = "Allow"
    actions = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem", "dynamodb:Query"]
    resources = [
      "arn:aws:dynamodb:*:*:table/${var.governor_table_name}",
      "arn:aws:dynamodb:*:*:table/${var.parked_tasks_table_name}",
      "arn:aws:dynamodb:*:*:table/${var.parked_tasks_table_name}/index/*",
    ]
    condition {
      test     = "ForAllValues:StringLike"
      variable = "dynamodb:LeadingKeys"
      values   = ["${var.app_name}#*", var.app_name]
    }
  }

  # ECR: pull only this app's own repo.
  statement {
    sid       = "OwnEcrRepo"
    effect    = "Allow"
    actions   = ["ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage", "ecr:BatchCheckLayerAvailability"]
    resources = [aws_ecr_repository.this.arn]
  }

  statement {
    sid       = "EcrAuthToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # GetAuthorizationToken doesn't support resource scoping — AWS-wide limitation, not a gap here
  }

  # CloudWatch Logs: only this app's log group.
  statement {
    sid       = "OwnLogGroup"
    effect    = "Allow"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.this.arn}:*"]
  }

  # CodeArtifact: read-only, shared across apps (the doc doesn't scope
  # this per-app — it's a shared upstream proxy).
  statement {
    sid       = "CodeArtifactReadOnly"
    effect    = "Allow"
    actions   = ["codeartifact:GetAuthorizationToken", "codeartifact:GetRepositoryEndpoint", "codeartifact:ReadFromRepository"]
    resources = ["*"]
  }

  # Explicitly no iam:PassRole statement at all — this role has no
  # legitimate reason to pass any role to anything.

  # Phase 9.1: invoke rights on the internal-auth mint Lambda, IAM-gated
  # per the doc ("ties trust to IAM identity instead of a rotated static
  # secret") rather than via a Lambda resource policy. Only granted once
  # environments/core has actually published the ARN — see
  # platform/knowledge/open-questions/phase9-1-internal-auth.md for the
  # remaining verification-side gap this doesn't close by itself.
  dynamic "statement" {
    for_each = var.internal_auth_lambda_arn == null ? [] : [1]
    content {
      sid       = "InvokeInternalAuthMint"
      effect    = "Allow"
      actions   = ["lambda:InvokeFunction"]
      resources = [var.internal_auth_lambda_arn]
    }
  }
}

resource "aws_iam_role_policy" "task" {
  name   = "dark-factory-${var.app_name}-task"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.task.json
}

# Phase 9.9 platform-wide guardrail (NOTES.md gap #2): the statements
# above are scoped grants for THIS app's own resources — they don't stop
# a future Terraform change from also granting this role access to app
# B's resources. This second policy is the belt-and-suspenders backstop,
# mirroring platform/infra/bootstrap/iam-deny-policy.tf's pattern but for
# app-to-app isolation instead of project-tag isolation: deny outright if
# the resource's app_name tag doesn't match this role's OWN app_name tag,
# using the aws:PrincipalTag/aws:ResourceTag ABAC comparison. *IfExists
# means untagged resources (e.g. the shared governor/parked_tasks tables,
# which are scoped by dynamodb:LeadingKeys instead of a resource tag) are
# unaffected — this only bites on resources that DO carry an app_name tag
# or would carry the wrong one.
data "aws_iam_policy_document" "task_abac_deny_guardrail" {
  statement {
    sid    = "DenyCrossAppResourceAccess"
    effect = "Deny"

    actions = [
      "ecs:DescribeServices", "ecs:UpdateService", "ecs:DescribeTasks",
      "ecs:StopTask", "ecs:RegisterTaskDefinition",
      "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:PutImage",
      "logs:PutLogEvents", "logs:CreateLogStream", "logs:GetLogEvents",
    ]

    resources = ["*"]

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "aws:ResourceTag/app_name"
      values   = ["$${aws:PrincipalTag/app_name}"]
    }
  }
}

resource "aws_iam_role_policy" "task_abac_deny_guardrail" {
  name   = "dark-factory-${var.app_name}-abac-deny-guardrail"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.task_abac_deny_guardrail.json
}
