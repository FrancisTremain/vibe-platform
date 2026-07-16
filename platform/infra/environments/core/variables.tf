variable "aws_region" {
  description = "AWS region the whole dark-factory platform lives in."
  type        = string
  default     = "ap-southeast-2"
}

variable "domain_name" {
  description = <<-EOT
    The platform's root domain, e.g. "example.com". Apps are served at
    "<app>.<domain_name>". REQUIRED, no default — see
    platform/knowledge/open-questions/domain-name.md. ACM cert covers this
    domain plus "*.<domain_name>".
  EOT
  type        = string
}

variable "create_hosted_zone" {
  description = "Whether Route53 should create the hosted zone for domain_name, or look up one that already exists."
  type        = bool
  default     = false
}

variable "vpc_cidr" {
  description = "CIDR block for the platform VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of availability zones to spread public/private subnets across."
  type        = number
  default     = 2
}

variable "egress_allowlist_domains" {
  description = "Domains the egress proxy permits outbound traffic to. See platform/knowledge/open-questions/egress-allowlist.md before adding to this list."
  type        = list(string)
  default     = ["github.com", "api.anthropic.com"]
}

variable "github_org_repo" {
  description = "org/repo allowed to assume the CI role and reference in tags/descriptions."
  type        = string
  default     = "FrancisTremain/vibe-platform"
}
