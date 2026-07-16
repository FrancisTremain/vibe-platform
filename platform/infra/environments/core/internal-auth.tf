# Phase 9.1. See platform/infra/lambdas/internal-auth/ for the Lambda
# source, and platform/knowledge/open-questions/phase9-1-waf-cannot-verify-kms.md
# for the real gap this doesn't fully close on its own (WAF can check the
# header's shape, not its cryptographic validity).

resource "aws_kms_key" "internal_auth" {
  description              = "dark-factory internal-auth token signing key (X-Internal-Auth)"
  key_usage                = "SIGN_VERIFY"
  customer_master_key_spec = "ECC_NIST_P256"
  deletion_window_in_days  = 7
}

resource "aws_kms_alias" "internal_auth" {
  name          = "alias/dark-factory-internal-auth"
  target_key_id = aws_kms_key.internal_auth.key_id
}

data "archive_file" "internal_auth_lambda" {
  type        = "zip"
  source_dir  = "${path.module}/../../lambdas/internal-auth"
  output_path = "${path.module}/.build/internal-auth.zip"
  excludes    = ["tests", "requirements-dev.txt", "__pycache__", ".pytest_cache"]
}

resource "aws_iam_role" "internal_auth_lambda" {
  name = "dark-factory-internal-auth"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "internal_auth_lambda_logs" {
  role       = aws_iam_role.internal_auth_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "internal_auth_lambda_kms" {
  statement {
    effect    = "Allow"
    actions   = ["kms:Sign", "kms:Verify"]
    resources = [aws_kms_key.internal_auth.arn]
  }
}

resource "aws_iam_role_policy" "internal_auth_lambda_kms" {
  name   = "kms-sign-verify"
  role   = aws_iam_role.internal_auth_lambda.id
  policy = data.aws_iam_policy_document.internal_auth_lambda_kms.json
}

resource "aws_lambda_function" "internal_auth_mint" {
  function_name    = "dark-factory-internal-auth-mint"
  role             = aws_iam_role.internal_auth_lambda.arn
  handler          = "mint_handler.handler"
  runtime          = "python3.12"
  timeout          = 5
  filename         = data.archive_file.internal_auth_lambda.output_path
  source_code_hash = data.archive_file.internal_auth_lambda.output_base64sha256

  environment {
    variables = {
      INTERNAL_AUTH_KMS_KEY_ID = aws_kms_key.internal_auth.key_id
    }
  }
}

resource "aws_lambda_function" "internal_auth_verify" {
  function_name    = "dark-factory-internal-auth-verify"
  role             = aws_iam_role.internal_auth_lambda.arn
  handler          = "verify_handler.handler"
  runtime          = "python3.12"
  timeout          = 5
  filename         = data.archive_file.internal_auth_lambda.output_path
  source_code_hash = data.archive_file.internal_auth_lambda.output_base64sha256

  environment {
    variables = {
      INTERNAL_AUTH_KMS_KEY_ID = aws_kms_key.internal_auth.key_id
    }
  }
}
