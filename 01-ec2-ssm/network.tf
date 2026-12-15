data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  az = data.aws_availability_zones.available.names[0]
}

# インターネットへの出口（IGW / NAT）は作らない。SSM は VPC エンドポイント経由のみ。
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-vpc" }
}

resource "aws_subnet" "app" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = var.app_subnet_cidr
  availability_zone = local.az

  tags = { Name = "${var.name_prefix}-app" }
}

resource "aws_subnet" "endpoint" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = var.endpoint_subnet_cidr
  availability_zone = local.az

  tags = { Name = "${var.name_prefix}-endpoint" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-private-rt" }
}

resource "aws_route_table_association" "app" {
  subnet_id      = aws_subnet.app.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "endpoint" {
  subnet_id      = aws_subnet.endpoint.id
  route_table_id = aws_route_table.private.id
}

# EC2 サブネット用の NACL。通常は全許可、fault = nacl_deny のときだけ 443 の送信を拒否する。
resource "aws_network_acl" "app" {
  vpc_id     = aws_vpc.this.id
  subnet_ids = [aws_subnet.app.id]

  tags = { Name = "${var.name_prefix}-app-nacl" }
}

resource "aws_network_acl_rule" "app_egress_deny_443" {
  count = var.fault == "nacl_deny" ? 1 : 0

  network_acl_id = aws_network_acl.app.id
  rule_number    = 90
  egress         = true
  protocol       = "tcp"
  rule_action    = "deny"
  cidr_block     = "0.0.0.0/0"
  from_port      = 443
  to_port        = 443
}

resource "aws_network_acl_rule" "app_egress_allow_all" {
  network_acl_id = aws_network_acl.app.id
  rule_number    = 100
  egress         = true
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
}

resource "aws_network_acl_rule" "app_ingress_allow_all" {
  network_acl_id = aws_network_acl.app.id
  rule_number    = 100
  egress         = false
  protocol       = "-1"
  rule_action    = "allow"
  cidr_block     = "0.0.0.0/0"
}
