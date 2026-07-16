# GitHub Actions OIDC federation (Phase 0 item 3 / Phase 9.3).
# This is the one identity every later `terraform apply` in this project
# uses instead of static AWS keys in GitHub secrets.

data "tls_certificate" "github" {
  url = "https://token.actions.githubusercontent.com/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com",
  ]

  thumbprint_list = [data.tls_certificate.github.certificates[0].sha1_fingerprint]
}

data "aws_iam_policy_document" "ci_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Restricts which repos (any branch/PR/tag within them) can assume this
    # role. Tighten further with a `:ref:refs/heads/main` suffix per repo if
    # you want to disallow PR-branch applies entirely.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for repo in var.github_repos : "repo:${repo}:*"]
    }
  }
}

resource "aws_iam_role" "ci" {
  name               = "dark-factory-ci"
  assume_role_policy = data.aws_iam_policy_document.ci_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ci_tag_guardrail" {
  role       = aws_iam_role.ci.name
  policy_arn = aws_iam_policy.tag_deny_guardrail.arn
}

# Deliberately no broad "PowerUserAccess"-style attachment here. Attach
# narrow, service-specific policies to this role per phase as each phase's
# Terraform is written (Phase 1 needs ec2/ecs/ecr/dynamodb/etc, Phase 3 needs
# sqs/lambda, and so on) rather than granting everything up front.

output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.github.arn
}

output "ci_role_arn" {
  value = aws_iam_role.ci.arn
}
