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
      Scenario = "01-ec2-ssm"
      # 障害名はタグに入れない（切り替えのたびに全リソースのタグが変わり、
      # Ops Agent から見た「直近の変更」に本来の原因以外が混ざるため）
    }
  }
}
