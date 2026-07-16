terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Local state for the bootstrap step only — the S3 backend it creates
  # doesn't exist yet at this point. Migrate to the S3 backend once
  # environments/core (Phase 1) creates it, then `terraform init -migrate-state`
  # this directory too so bootstrap state isn't left stranded on disk.
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project = "dark-factory"
    }
  }
}

data "aws_vpc" "default" {
  count   = var.default_vpc_id == null ? 1 : 0
  default = true
}

locals {
  default_vpc_id = var.default_vpc_id != null ? var.default_vpc_id : data.aws_vpc.default[0].id
}
