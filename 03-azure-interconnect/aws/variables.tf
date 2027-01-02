variable "region" {
  description = "Azure の eastus とつなぐときは us-east-1"
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  type    = string
  default = "opsagent-azure"
}

variable "vpc_cidr" {
  type    = string
  default = "10.40.0.0/16"
}

variable "azure_vnet_cidr" {
  description = "Azure 側 VNet の CIDR（azure/ の vnet_cidr と合わせる）"
  type        = string
  default     = "192.168.0.0/20"
}

variable "vgw_asn" {
  type    = number
  default = 64512
}

variable "dxgw_asn" {
  type    = number
  default = 64513
}

variable "instance_type" {
  type    = string
  default = "t4g.nano"
}

variable "flow_log_retention_days" {
  type    = number
  default = 3
}

variable "fault" {
  description = <<-EOT
    注入する障害（AWS 側）。terraform apply -var fault=<値> で切り替える。
      none                       : 正常
      vpc_route_missing          : VGW からの経路伝播を止め、VPC のルートテーブルから Azure 宛てのルートをなくす
      dxgw_allowed_prefix_wrong  : DXGW の許可プレフィックスを VPC と関係ない CIDR にする（Azure に経路が広告されない）
      ec2_sg_blocks_azure        : EC2 の SG から Azure からの受信許可を外す
    Azure 側の障害は azure/ の fault 変数で入れる。
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "vpc_route_missing",
      "dxgw_allowed_prefix_wrong",
      "ec2_sg_blocks_azure",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
