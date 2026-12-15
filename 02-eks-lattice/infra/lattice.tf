# サービスネットワークは Terraform で作り、サービス（HTTPRoute 由来）は Gateway API Controller が作る。
# Gateway 名をサービスネットワーク名と同じにすると、コントローラーがこのサービスネットワークを使う。

resource "aws_vpclattice_service_network" "this" {
  name      = var.service_network_name
  auth_type = "AWS_IAM"
}

# ---------- 認証ポリシー ----------
data "aws_iam_policy_document" "auth_allow_all" {
  statement {
    effect    = "Allow"
    actions   = ["vpc-lattice-svcs:Invoke"]
    resources = ["*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

# fault = auth_policy_blocks_consumer: 提供側 VPC からの呼び出しだけ許可する（利用側からは 403）
data "aws_iam_policy_document" "auth_provider_only" {
  statement {
    effect    = "Allow"
    actions   = ["vpc-lattice-svcs:Invoke"]
    resources = ["*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringEquals"
      variable = "vpc-lattice-svcs:SourceVpc"
      values   = [aws_vpc.provider.id]
    }
  }
}

resource "aws_vpclattice_auth_policy" "this" {
  resource_identifier = aws_vpclattice_service_network.this.arn
  policy = (
    var.fault == "auth_policy_blocks_consumer"
    ? data.aws_iam_policy_document.auth_provider_only.json
    : data.aws_iam_policy_document.auth_allow_all.json
  )
}

# ---------- 提供側 VPC の関連付け（クラスター内のクライアント Pod 用） ----------
resource "aws_security_group" "provider_association" {
  name        = "${var.name_prefix}-provider-assoc-sg"
  description = "SG for provider VPC association to the service network"
  vpc_id      = aws_vpc.provider.id
}

resource "aws_vpc_security_group_ingress_rule" "provider_association_http" {
  security_group_id = aws_security_group.provider_association.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = var.provider_vpc_cidr
}

resource "aws_vpclattice_service_network_vpc_association" "provider" {
  service_network_identifier = aws_vpclattice_service_network.this.id
  vpc_identifier             = aws_vpc.provider.id
  security_group_ids         = [aws_security_group.provider_association.id]
}

# ---------- 利用側 VPC の関連付け ----------
resource "aws_security_group" "consumer_association" {
  name        = "${var.name_prefix}-consumer-assoc-sg"
  description = "SG for consumer VPC association to the service network"
  vpc_id      = aws_vpc.consumer.id
}

resource "aws_vpc_security_group_ingress_rule" "consumer_association_http" {
  count = var.fault == "consumer_association_sg_blocked" ? 0 : 1

  security_group_id = aws_security_group.consumer_association.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = var.consumer_vpc_cidr
}

resource "aws_vpclattice_service_network_vpc_association" "consumer" {
  count = var.fault == "consumer_vpc_association_missing" ? 0 : 1

  service_network_identifier = aws_vpclattice_service_network.this.id
  vpc_identifier             = aws_vpc.consumer.id
  security_group_ids         = [aws_security_group.consumer_association.id]
}
