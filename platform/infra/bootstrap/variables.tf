variable "aws_region" {
  description = "AWS region the whole dark-factory platform lives in."
  type        = string
  default     = "us-east-1"
}

variable "github_org" {
  description = "GitHub org or user that owns the platform/app repos."
  type        = string
}

variable "github_repos" {
  description = "List of \"org/repo\" slugs allowed to assume the CI role via OIDC."
  type        = list(string)
}

variable "default_vpc_id" {
  description = "The account's default VPC ID, explicitly carved out of every deny-guardrail exception so it can never be targeted by dark-factory automation. Leave null to look it up automatically."
  type        = string
  default     = null
}
