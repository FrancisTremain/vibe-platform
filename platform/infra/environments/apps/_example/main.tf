# Template for onboarding a new app — copy this directory to
# environments/apps/<real-app-name>/, fill in container_image and a
# unique listener_rule_priority_base, then `terraform init && terraform apply`.
# This _example directory itself is never applied for real (see README.md).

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
    key          = "apps/_example/terraform.tfstate"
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

locals {
  platform_params = [
    "/platform/vpc/id",
    "/platform/vpc/private-subnet-ids",
    "/platform/ecs/cluster-arn",
    "/platform/alb/security-group-id",
    "/platform/alb/https-listener-arn",
    "/platform/ecs/task-execution-role-arn",
    "/platform/dynamodb/governor-table",
    "/platform/dynamodb/parked-tasks-table",
    "/platform/egress-proxy/security-group-id",
    "/platform/vpc-endpoints/security-group-id",
  ]
}

data "aws_ssm_parameter" "platform" {
  for_each = toset(local.platform_params)
  name     = each.value
}

data "aws_route53_zone" "platform" {
  # domain_name isn't published to SSM as a bare value the app needs
  # separately from the ALB — reuse whatever environments/core used.
  name = "example.com" # TODO: replace with the real platform domain
}

module "app" {
  source = "../../../modules/app-blue-green"

  app_name        = "example"
  container_image = "<account-id>.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-example:latest"

  listener_rule_priority_base = 10

  vpc_id                      = data.aws_ssm_parameter.platform["/platform/vpc/id"].value
  private_subnet_ids          = split(",", data.aws_ssm_parameter.platform["/platform/vpc/private-subnet-ids"].value)
  ecs_cluster_arn             = data.aws_ssm_parameter.platform["/platform/ecs/cluster-arn"].value
  alb_security_group_id       = data.aws_ssm_parameter.platform["/platform/alb/security-group-id"].value
  alb_https_listener_arn      = data.aws_ssm_parameter.platform["/platform/alb/https-listener-arn"].value
  ecs_task_execution_role_arn = data.aws_ssm_parameter.platform["/platform/ecs/task-execution-role-arn"].value
  domain_name                 = data.aws_route53_zone.platform.name
  governor_table_name         = data.aws_ssm_parameter.platform["/platform/dynamodb/governor-table"].value
  parked_tasks_table_name     = data.aws_ssm_parameter.platform["/platform/dynamodb/parked-tasks-table"].value

  egress_proxy_security_group_id  = data.aws_ssm_parameter.platform["/platform/egress-proxy/security-group-id"].value
  vpc_endpoints_security_group_id = data.aws_ssm_parameter.platform["/platform/vpc-endpoints/security-group-id"].value
}

output "app_url" {
  value = module.app.url
}
