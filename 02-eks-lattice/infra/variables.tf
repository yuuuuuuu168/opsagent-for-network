variable "region" {
  description = "検証に使うリージョン。Ops Agent for networking の対応リージョンに合わせる"
  type        = string
  default     = "ap-northeast-1"
}

variable "name_prefix" {
  type    = string
  default = "opsagent-lattice"
}

variable "service_network_name" {
  description = "VPC Lattice サービスネットワーク名。k8s/gateway.yaml の Gateway 名と一致させる"
  type        = string
  default     = "opsagent-sn"
}

variable "provider_vpc_cidr" {
  description = "EKS（サービス提供側）の VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "consumer_vpc_cidr" {
  description = "クライアント EC2（サービス利用側）の VPC"
  type        = string
  default     = "10.30.0.0/16"
}

variable "kubernetes_version" {
  description = "EKS の Kubernetes バージョン。作成時点で標準サポート中のものを指定する"
  type        = string
  default     = "1.34"
}

variable "node_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "node_count" {
  type    = number
  default = 2
}

variable "client_instance_type" {
  type    = string
  default = "t4g.micro"
}

variable "app_port" {
  description = "バックエンド Pod が待ち受けるポート（k8s/app.yaml と合わせる）"
  type        = number
  default     = 80
}

variable "flow_log_retention_days" {
  type    = number
  default = 3
}

variable "fault" {
  description = <<-EOT
    注入する障害。terraform apply -var fault=<値> で切り替える。
      none                              : 正常
      node_sg_lattice_prefix_missing    : クラスター SG から VPC Lattice のプレフィックスリストの受信許可を外す
      consumer_vpc_association_missing  : 利用側 VPC とサービスネットワークの関連付けを外す
      consumer_association_sg_blocked   : 利用側 VPC の関連付けに付けた SG から受信許可を外す
      auth_policy_blocks_consumer       : 認証ポリシーを提供側 VPC からのみ許可にする（利用側は 403）
    Kubernetes 側の障害は k8s/faults/ のマニフェストで入れる。
  EOT
  type        = string
  default     = "none"

  validation {
    condition = contains([
      "none",
      "node_sg_lattice_prefix_missing",
      "consumer_vpc_association_missing",
      "consumer_association_sg_blocked",
      "auth_policy_blocks_consumer",
    ], var.fault)
    error_message = "fault の値が不正です。variables.tf の説明を確認してください。"
  }
}
