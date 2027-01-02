# t4g を使える AZ だけに絞る（us-east-1 には提供されない AZ がある）
data "aws_ec2_instance_type_offerings" "this" {
  location_type = "availability-zone"

  filter {
    name   = "instance-type"
    values = [var.instance_type]
  }
}

# IGW も NAT Gateway も作らない、完全プライベートな VPC
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-vpc" }
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.this.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone = sort(data.aws_ec2_instance_type_offerings.this.locations)[0]

  tags = { Name = "${var.name_prefix}-private" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-private-rt" }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# ---------- VGW と Direct Connect gateway ----------
# VPC が 1 つなので、時間課金のある TGW ではなく VGW を使う
resource "aws_vpn_gateway" "this" {
  vpc_id          = aws_vpc.this.id
  amazon_side_asn = var.vgw_asn

  tags = { Name = "${var.name_prefix}-vgw" }
}

# Azure から BGP で届いた経路をルートテーブルへ自動で反映する
resource "aws_vpn_gateway_route_propagation" "private" {
  count = var.fault == "vpc_route_missing" ? 0 : 1

  vpn_gateway_id = aws_vpn_gateway.this.id
  route_table_id = aws_route_table.private.id
}

# Interconnect の接続先
resource "aws_dx_gateway" "this" {
  name            = "${var.name_prefix}-dxgw"
  amazon_side_asn = var.dxgw_asn
}

resource "aws_dx_gateway_association" "vgw" {
  dx_gateway_id         = aws_dx_gateway.this.id
  associated_gateway_id = aws_vpn_gateway.this.id

  # Azure 側に広告するプレフィックス。VPC の CIDR と同じか、それより広くないと経路は広告されない
  allowed_prefixes = [
    var.fault == "dxgw_allowed_prefix_wrong" ? "172.31.255.0/24" : var.vpc_cidr
  ]
}
