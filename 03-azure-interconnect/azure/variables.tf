variable "subscription_id" {
  description = "az account show --query id -o tsv で確認する"
  type        = string
}

variable "ssh_public_key" {
  description = "AWS の EC2 で作った SSH 公開鍵。EC2 からこの VM へ SSH するときに使う"
  type        = string
}

variable "name_prefix" {
  type    = string
  default = "opsagent-azure"
}

variable "location" {
  description = "AWS us-east-1 の相手は eastus に固定"
  type        = string
  default     = "eastus"
}

variable "vnet_cidr" {
  type    = string
  default = "192.168.0.0/20"
}

variable "aws_vpc_cidr" {
  description = "AWS 側 VPC の CIDR（aws/ の vpc_cidr と合わせる）"
  type        = string
  default     = "10.40.0.0/16"
}

variable "vm_size" {
  description = "新しいサブスクリプションは最安の B 系 v2 の上限が 0 のため、すぐ使える中で最安の Arm サイズにする"
  type        = string
  default     = "Standard_D1pls_v7"
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "fault" {
  description = <<-EOT
    注入する障害（Azure 側）。terraform apply -var fault=<値> で切り替える。
      none                 : 正常
      azure_route_missing  : VM のサブネットでゲートウェイからの経路伝播を止め、AWS 宛てのルートをなくす
      azure_nsg_blocks     : VM の NSG から AWS からの受信許可を外す
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "azure_route_missing",
      "azure_nsg_blocks",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
