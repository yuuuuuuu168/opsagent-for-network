variable "name" {
  type    = string
  default = "opsagent-azure"
}

variable "peering_location" {
  description = "Interconnect の接続拠点。AWS us-east-1 と Azure eastus の組み合わせは useast"
  type        = string
  default     = "useast"
}
