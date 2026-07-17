# Phase 5. See platform/infra/lambdas/log-kickoff/ for source.
#
# NOTES — what's real vs. placeholder here:
# - The classifier Lambda (handler.py + classify.py) is real and tested.
# - The Step Functions state machine is real and reaches a named
#   GovernorCheck state (the build doc's own verification bar for Phase
#   5), then gates on the regex pre-filter by design — no per-event LLM
#   call backs it up; see phase5-haiku-injection-check.md for why that
#   was rejected in favor of required CI checks + CODEOWNERS + network
#   isolation. This is a "merge if it looks good, escalate only
#   sometimes" factory, not a human-reviews-everything one.
# - The "fix-agent" ECS task definition below runs a PLACEHOLDER image
#   (busybox) that does nothing — there is no real "claude -p with repo
#   access and fix-and-PR instructions" container built yet. Wiring the
#   state machine to something real now (rather than waiting) means the
#   orchestration itself — governor check, injection gate, task
#   invocation, failure handling — is provable today; only the fix
#   agent's actual image needs replacing later.

resource "aws_cloudwatch_log_group" "log_kickoff" {
  name              = "/dark-factory/log-kickoff"
  retention_in_days = 14
}

data "archive_file" "log_kickoff_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../../lambdas/log-kickoff"
  output_path = "${path.module}/.build/log-kickoff.zip"
  excludes    = ["tests", "requirements-dev.txt", "__pycache__", ".pytest_cache", "state-machine.asl.json"]
}

resource "aws_iam_role" "log_kickoff_lambda" {
  name = "dark-factory-log-kickoff"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "log_kickoff_lambda_logs" {
  role       = aws_iam_role.log_kickoff_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "log_kickoff_lambda" {
  statement {
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.governor_reserve.arn]
  }

  statement {
    effect    = "Allow"
    actions   = ["states:StartExecution"]
    resources = [aws_sfn_state_machine.log_kickoff.arn]
  }
}

resource "aws_iam_role_policy" "log_kickoff_lambda" {
  name   = "invoke-governor-and-start-execution"
  role   = aws_iam_role.log_kickoff_lambda.id
  policy = data.aws_iam_policy_document.log_kickoff_lambda.json
}

resource "aws_lambda_function" "log_kickoff_classifier" {
  function_name    = "dark-factory-log-kickoff-classifier"
  role             = aws_iam_role.log_kickoff_lambda.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  timeout          = 30
  filename         = data.archive_file.log_kickoff_lambda.output_path
  source_code_hash = data.archive_file.log_kickoff_lambda.output_base64sha256

  environment {
    variables = {
      GOVERNOR_LAMBDA_NAME           = aws_lambda_function.governor_reserve.function_name
      STATE_MACHINE_ARN              = aws_sfn_state_machine.log_kickoff.arn
      TOKEN_ESTIMATE_PER_FIX_ATTEMPT = "50000"
    }
  }
}

# CloudWatch Logs subscription filters must target a Lambda that's
# granted permission to be invoked BY that specific log group — this is
# separate from the invoke role above (which is what the Lambda itself
# assumes, not who can call it).
resource "aws_lambda_permission" "allow_cloudwatch_logs" {
  statement_id  = "AllowCloudWatchLogsInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.log_kickoff_classifier.function_name
  principal     = "logs.${var.aws_region}.amazonaws.com"
  source_arn    = "arn:aws:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:log-group:*:*"
}

# --- Governor Lambda (Phase 4) deployment — the code was written and
# unit tested in a prior session but had no aws_lambda_function resource
# yet. Added here since log-kickoff is its first real caller. ---

data "archive_file" "governor_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../../lambdas/governor"
  output_path = "${path.module}/.build/governor.zip"
  excludes    = ["tests", "requirements-dev.txt", "__pycache__", ".pytest_cache"]
}

resource "aws_iam_role" "governor_lambda" {
  name = "dark-factory-governor"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "governor_lambda_logs" {
  role       = aws_iam_role.governor_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "governor_lambda_dynamodb" {
  statement {
    effect  = "Allow"
    actions = ["dynamodb:Query", "dynamodb:PutItem"]
    resources = [
      aws_dynamodb_table.governor.arn,
      "${aws_dynamodb_table.governor.arn}/index/*",
    ]
  }
}

resource "aws_iam_role_policy" "governor_lambda_dynamodb" {
  name   = "governor-table-access"
  role   = aws_iam_role.governor_lambda.id
  policy = data.aws_iam_policy_document.governor_lambda_dynamodb.json
}

resource "aws_lambda_function" "governor_reserve" {
  function_name    = "dark-factory-governor-reserve"
  role             = aws_iam_role.governor_lambda.arn
  handler          = "handler.reserve"
  runtime          = "python3.12"
  timeout          = 10
  filename         = data.archive_file.governor_lambda.output_path
  source_code_hash = data.archive_file.governor_lambda.output_base64sha256

  environment {
    variables = {
      GOVERNOR_TABLE_NAME = aws_dynamodb_table.governor.name
    }
  }
}

# --- Step Functions state machine ---

resource "aws_iam_role" "log_kickoff_sfn" {
  name = "dark-factory-log-kickoff-sfn"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

data "aws_iam_policy_document" "log_kickoff_sfn" {
  statement {
    effect    = "Allow"
    actions   = ["ecs:RunTask"]
    resources = [aws_ecs_task_definition.fix_agent.arn]
  }

  statement {
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = [aws_iam_role.ecs_task_execution.arn, aws_iam_role.fix_agent_task.arn]
  }

  statement {
    effect  = "Allow"
    actions = ["events:PutTargets", "events:PutRule", "events:DescribeRule"]
    # required by Step Functions' .sync ECS integration, which polls via
    # an AWS-managed EventBridge rule under the hood
    resources = ["arn:aws:events:*:*:rule/StepFunctionsGetEventsForECSTaskRule"]
  }
}

resource "aws_iam_role_policy" "log_kickoff_sfn" {
  name   = "run-fix-agent-task"
  role   = aws_iam_role.log_kickoff_sfn.id
  policy = data.aws_iam_policy_document.log_kickoff_sfn.json
}

resource "aws_sfn_state_machine" "log_kickoff" {
  name     = "dark-factory-log-kickoff"
  role_arn = aws_iam_role.log_kickoff_sfn.arn

  definition = templatefile("${path.module}/../../lambdas/log-kickoff/state-machine.asl.json", {
    ecs_cluster_arn               = aws_ecs_cluster.this.arn
    fix_agent_task_definition_arn = aws_ecs_task_definition.fix_agent.arn
    private_subnet_ids_json       = jsonencode(aws_subnet.private[*].id)
    fix_agent_security_group_id   = aws_security_group.fix_agent.id
  })
}

# --- Fix-agent task (placeholder image — see file header NOTES) ---

resource "aws_security_group" "fix_agent" {
  name        = "dark-factory-fix-agent"
  description = "Fix-agent task: no inbound, egress via the platform proxy/endpoints only"
  vpc_id      = aws_vpc.this.id

  # Same Phase 9.9 scoping as modules/app-blue-green's task SG — the
  # fix-agent needs the proxy (to reach github.com/api.anthropic.com) and
  # the interface endpoints (its own image pull/log delivery), nothing
  # else.
  egress {
    description     = "To the egress proxy (HTTP_PROXY target)"
    from_port       = 3128
    to_port         = 3128
    protocol        = "tcp"
    security_groups = [aws_security_group.egress_proxy.id]
  }

  egress {
    description     = "To platform interface endpoints (ECR pull, log delivery)"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.vpc_endpoints.id]
  }

  tags = {
    Name = "dark-factory-fix-agent"
  }
}

resource "aws_iam_role" "fix_agent_task" {
  name = "dark-factory-fix-agent-task"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_cloudwatch_log_group" "fix_agent" {
  name              = "/dark-factory/fix-agent"
  retention_in_days = 14
}

resource "aws_ecs_task_definition" "fix_agent" {
  family                   = "dark-factory-fix-agent"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.fix_agent_task.arn

  # PLACEHOLDER: busybox that exits 0 immediately. Replace with a real
  # image (checks out the app's repo, runs `claude -p` with the
  # fix-and-PR instruction) before this does anything useful. Wiring the
  # orchestration to something real now means the state machine's
  # plumbing is provable without waiting on that image.
  container_definitions = jsonencode([
    {
      name      = "fix-agent"
      image     = "public.ecr.aws/docker/library/busybox:latest"
      essential = true
      command   = ["true"]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.fix_agent.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "fix-agent"
        }
      }
    }
  ])
}
