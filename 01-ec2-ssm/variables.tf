variable "region" {
  description = "検証に使うリージョン。Ops Agent for networking の対応リージョンに合わせる"
  type        = string
  default     = "ap-northeast-1"
}

variable "name_prefix" {
  description = "リソース名の接頭辞"
  type        = string
  default     = "opsagent-ssm"
}

variable "vpc_cidr" {
  type    = string
  default = "10.10.0.0/16"
}

variable "app_subnet_cidr" {
  description = "EC2 を置くサブネット"
  type        = string
  default     = "10.10.1.0/24"
}

variable "endpoint_subnet_cidr" {
  description = "VPC エンドポイントを置くサブネット（NACL の影響を受けるよう EC2 と分ける）"
  type        = string
  default     = "10.10.10.0/24"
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
    注入する障害。terraform apply -var fault=<値> で切り替える。
      none                          : 正常（SSM 接続できる）
      instance_sg_egress            : EC2 の SG から 443 の egress を外す
      endpoint_sg_ingress           : エンドポイントの SG から 443 の ingress を外す
      ssmmessages_endpoint_missing  : ssmmessages エンドポイントだけ作らない（登録はされるがセッションが張れない）
      endpoint_private_dns_disabled : エンドポイントのプライベート DNS を無効にする
      nacl_deny                     : EC2 サブネットの NACL で 443 の送信を拒否する
      endpoint_policy_deny          : エンドポイントのポリシーで全アクションを拒否する（ネットワークの経路は正常）
      iam_missing                   : インスタンスプロファイルから SSM の権限を外す（ネットワーク以外が原因の対照ケース）
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "instance_sg_egress",
      "endpoint_sg_ingress",
      "ssmmessages_endpoint_missing",
      "endpoint_private_dns_disabled",
      "nacl_deny",
      "endpoint_policy_deny",
      "iam_missing",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
