variable "region" {
  description = "OCI との Interconnect は us-east-1 のみ対応"
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  type    = string
  default = "opsagent-oci"
}

variable "vpc_cidr" {
  type    = string
  default = "10.40.0.0/16"
}

variable "oci_vcn_cidr" {
  description = "OCI 側 VCN の CIDR（oci/ の vcn_cidr と合わせる）"
  type        = string
  default     = "192.168.0.0/16"
}

variable "tgw_asn" {
  type    = number
  default = 64512
}

variable "dxgw_asn" {
  type    = number
  default = 64513
}

variable "instance_type" {
  type    = string
  default = "t4g.micro"
}

variable "flow_log_retention_days" {
  type    = number
  default = 3
}

variable "fault" {
  description = <<-EOT
    注入する障害（AWS 側）。terraform apply -var fault=<値> で切り替える。
      none                       : 正常
      vpc_route_missing          : VPC のルートテーブルから OCI 宛てのルートを消す
      dxgw_allowed_prefix_wrong  : DXGW の許可プレフィックスを VPC と関係ない CIDR にする（OCI に経路が広告されない）
      ec2_sg_blocks_oci          : EC2 の SG から OCI からの受信許可を外す
    OCI 側の障害は oci/ の fault 変数で入れる。
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "vpc_route_missing",
      "dxgw_allowed_prefix_wrong",
      "ec2_sg_blocks_oci",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
