terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    # azurerm では SKU「MultiCloud」の回線を作れないため azapi を使う
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    # hashicorp/aws は Interconnect 未対応（v6.75.0 時点）のため awscc を使う
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.0"
    }
  }
}

provider "azurerm" {
  subscription_id = local.azure.subscription_id
  features {}
}

provider "azapi" {
  subscription_id = local.azure.subscription_id
}

provider "awscc" {
  region = "us-east-1"
}
