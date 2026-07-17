# Phase 9.1 WAF ACL. Reads platform-core's ALB ARN via SSM (never raw
# remote state, per the doc's repo-topology rule). See
# platform/knowledge/open-questions/phase9-1-waf-cannot-verify-kms.md —
# the X-Internal-Auth check below is a shape/presence match only; WAF
# cannot verify the KMS signature itself.

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "dark-factory-terraform-state-506715795629"
    key          = "governance/waf/terraform.tfstate"
    region       = "ap-southeast-2"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-southeast-2"

  default_tags {
    tags = {
      Project = "dark-factory"
    }
  }
}

data "aws_ssm_parameter" "alb_arn" {
  name = "/platform/alb/arn"
}

resource "aws_wafv2_web_acl" "this" {
  name  = "dark-factory"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "dark-factory"
    sampled_requests_enabled   = true
  }

  rule {
    name     = "aws-managed-core-rule-set"
    priority = 0

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-managed-core-rule-set"
      sampled_requests_enabled   = true
    }
  }

  rule {
    name     = "rate-limit"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 2000 # requests per 5-minute window per IP
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit"
      sampled_requests_enabled   = true
    }
  }

  # Requires X-Force-Target to carry a well-formed X-Internal-Auth token
  # ALONGSIDE it — blocks the trivial "just send the header" case, but is
  # NOT cryptographic verification (WAF can't call KMS). See this file's
  # header comment.
  rule {
    name     = "force-target-requires-auth-shape"
    priority = 2

    action {
      block {}
    }

    statement {
      and_statement {
        statement {
          size_constraint_statement {
            field_to_match {
              single_header {
                name = "x-force-target"
              }
            }
            comparison_operator = "GT"
            size                = 0
            text_transformation {
              priority = 0
              type     = "NONE"
            }
          }
        }

        statement {
          not_statement {
            statement {
              regex_match_statement {
                regex_string = "^[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+$"
                field_to_match {
                  single_header {
                    name = "x-internal-auth"
                  }
                }
                text_transformation {
                  priority = 0
                  type     = "NONE"
                }
              }
            }
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "force-target-requires-auth-shape"
      sampled_requests_enabled   = true
    }
  }
}

resource "aws_wafv2_web_acl_association" "alb" {
  resource_arn = data.aws_ssm_parameter.alb_arn.value
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}
