# Account-level guardrail (Phase 0 item 2 / non-negotiable constraint):
# the dark-factory-ci role can only create/modify resources tagged
# Project=dark-factory. See bootstrap/README.md for the honest limitations
# of AWS's tag-condition support — this is a strong guardrail, not a proof.
#
# Pattern: for each mutating action, deny it unless the resource being
# acted on already carries the tag (aws:ResourceTag) OR the request itself
# is creating the resource with the tag (aws:RequestTag) — the *IfExists
# variants mean an action that doesn't support the condition key at all is
# not silently allowed through by omission; add such actions to the
# explicit untaggable-action deny list below instead.

data "aws_iam_policy_document" "tag_deny_guardrail" {
  statement {
    sid    = "DenyMutationsWithoutProjectTag"
    effect = "Deny"

    actions = [
      # EC2 / networking
      "ec2:CreateVpc", "ec2:CreateSubnet", "ec2:CreateSecurityGroup",
      "ec2:RunInstances", "ec2:CreateNatGateway", "ec2:CreateNetworkInterface",
      "ec2:TerminateInstances", "ec2:DeleteSubnet", "ec2:DeleteSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
      "ec2:ModifyVpcAttribute",

      # ECS / ECR
      "ecs:CreateCluster", "ecs:CreateService", "ecs:UpdateService",
      "ecs:DeleteCluster", "ecs:DeleteService", "ecs:RegisterTaskDefinition",
      "ecr:CreateRepository", "ecr:DeleteRepository", "ecr:PutImage",

      # DynamoDB
      "dynamodb:CreateTable", "dynamodb:DeleteTable", "dynamodb:UpdateTable",

      # Lambda
      "lambda:CreateFunction", "lambda:DeleteFunction",
      "lambda:UpdateFunctionCode", "lambda:UpdateFunctionConfiguration",

      # S3
      "s3:CreateBucket", "s3:DeleteBucket", "s3:PutBucketPolicy",

      # ELB
      "elasticloadbalancing:CreateLoadBalancer",
      "elasticloadbalancing:DeleteLoadBalancer",
      "elasticloadbalancing:CreateTargetGroup",
      "elasticloadbalancing:DeleteTargetGroup",
      "elasticloadbalancing:CreateListener",
      "elasticloadbalancing:DeleteListener",

      # SSM / KMS
      "ssm:PutParameter", "ssm:DeleteParameter",
      "kms:CreateKey", "kms:ScheduleKeyDeletion",

      # Step Functions / EventBridge / SQS
      "states:CreateStateMachine", "states:DeleteStateMachine",
      "events:PutRule", "events:DeleteRule",
      "sqs:CreateQueue", "sqs:DeleteQueue",

      # CloudWatch Logs
      "logs:CreateLogGroup", "logs:DeleteLogGroup", "logs:PutSubscriptionFilter",

      # ACM / Route53
      "acm:RequestCertificate", "acm:DeleteCertificate",
      "route53:ChangeResourceRecordSets", "route53:CreateHostedZone",

      # CodeDeploy / CodeArtifact
      "codedeploy:CreateApplication", "codedeploy:CreateDeploymentGroup",
      "codeartifact:CreateDomain", "codeartifact:CreateRepository",

      # WAFv2
      "wafv2:CreateWebACL", "wafv2:DeleteWebACL", "wafv2:UpdateWebACL",
    ]

    resources = ["*"]

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "aws:ResourceTag/Project"
      values   = ["dark-factory"]
    }

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "aws:RequestTag/Project"
      values   = ["dark-factory"]
    }
  }

  # Belt-and-suspenders for the specific untaggable actions this project
  # cares about, since the actions above don't reliably support
  # aws:ResourceTag/aws:RequestTag on every provider version.
  statement {
    sid    = "DenyDefaultVpcMutation"
    effect = "Deny"

    actions = [
      "ec2:DeleteVpc",
      "ec2:ModifyVpcAttribute",
      "ec2:CreateSubnet",
      "ec2:CreateDefaultSubnet",
    ]

    resources = [
      "arn:aws:ec2:*:*:vpc/${local.default_vpc_id}",
    ]
  }

  statement {
    sid    = "DenyIamUserAndAccountLevelChanges"
    effect = "Deny"

    actions = [
      "iam:CreateUser",
      "iam:DeleteUser",
      "iam:CreateAccessKey",
      "iam:UpdateAccountPasswordPolicy",
      "iam:DeleteAccountAlias",
      "organizations:*",
    ]

    resources = ["*"]
  }

  # iam:PassRole is how a compromised/over-eager task hands itself a more
  # powerful identity — restrict it to roles this project itself creates
  # (tagged), never to arbitrary roles in the account (e.g. an existing
  # admin role).
  statement {
    sid       = "DenyPassRoleWithoutProjectTag"
    effect    = "Deny"
    actions   = ["iam:PassRole"]
    resources = ["*"]

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "aws:ResourceTag/Project"
      values   = ["dark-factory"]
    }
  }
}

resource "aws_iam_policy" "tag_deny_guardrail" {
  name        = "dark-factory-tag-deny-guardrail"
  description = "Denies mutating actions against resources not tagged Project=dark-factory, plus explicit denies for untaggable high-risk actions (default VPC, IAM users, cross-account PassRole)."
  policy      = data.aws_iam_policy_document.tag_deny_guardrail.json
}
