variable "region" {
  description = "Oracle Interconnect for AWS は Ashburn（AWS の us-east-1 に対応）"
  type        = string
  default     = "us-ashburn-1"
}

variable "config_file_profile" {
  description = "~/.oci/config のプロファイル名"
  type        = string
  default     = "DEFAULT"
}

variable "tenancy_ocid" {
  description = "テナンシーの OCID（可用性ドメインの取得に使う）"
  type        = string
}

variable "compartment_ocid" {
  description = "リソースを作るコンパートメントの OCID"
  type        = string
}

variable "name_prefix" {
  type    = string
  default = "opsagent-oci"
}

variable "vcn_cidr" {
  type    = string
  default = "192.168.0.0/16"
}

variable "aws_vpc_cidr" {
  description = "AWS 側 VPC の CIDR（aws/ の vpc_cidr と合わせる）"
  type        = string
  default     = "10.40.0.0/16"
}

variable "instance_shape" {
  type    = string
  default = "VM.Standard.A1.Flex"
}

variable "instance_ocpus" {
  description = "Flex シェイプのときだけ使う"
  type        = number
  default     = 1
}

variable "instance_memory_gbs" {
  description = "Flex シェイプのときだけ使う"
  type        = number
  default     = 6
}

variable "ssh_public_key" {
  description = "任意。Bastion などから入りたい場合に指定する"
  type        = string
  default     = ""
}

variable "fault" {
  description = <<-EOT
    注入する障害（OCI 側）。terraform apply -var fault=<値> で切り替える。
      none                      : 正常
      oci_route_missing         : サブネットのルート表から AWS 宛てのルートを消す
      oci_security_list_blocks  : セキュリティ・リストから AWS からの受信許可を外す
    Ops Agent からは OCI 側が見えない想定なので、AWS 側の障害との「見え方の違い」を確かめる用途。
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "oci_route_missing",
      "oci_security_list_blocks",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
