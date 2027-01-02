terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

# 認証は az login の結果を使う
provider "azurerm" {
  subscription_id = var.subscription_id

  # 新しいサブスクリプションでは未登録なので、使うサービスを登録する（無料）
  resource_providers_to_register = ["Microsoft.Compute", "Microsoft.Network"]

  features {}
}
