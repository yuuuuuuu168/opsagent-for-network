terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project  = "opsagent-for-network"
      Scenario = "02-eks-lattice"
      # 障害名はタグに入れない（Ops Agent から見た「直近の変更」を本来の原因だけにするため）
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}
