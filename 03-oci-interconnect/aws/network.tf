data "aws_availability_zones" "available" {
  state = "available"
}

# EC2 は SSM で操作するためパブリックサブネットに置く（受信は OCI からだけ許可）
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-vpc" }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-igw" }
}

resource "aws_subnet" "this" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = { Name = "${var.name_prefix}-subnet" }
}

resource "aws_route_table" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name_prefix}-rt" }
}

resource "aws_route" "internet" {
  route_table_id         = aws_route_table.this.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route" "to_oci" {
  count = var.fault == "vpc_route_missing" ? 0 : 1

  route_table_id         = aws_route_table.this.id
  destination_cidr_block = var.oci_vcn_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.this.id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.this]
}

resource "aws_route_table_association" "this" {
  subnet_id      = aws_subnet.this.id
  route_table_id = aws_route_table.this.id
}

# ---------- Transit Gateway ----------
resource "aws_ec2_transit_gateway" "this" {
  description                     = "${var.name_prefix} TGW"
  amazon_side_asn                 = var.tgw_asn
  default_route_table_association = "enable"
  default_route_table_propagation = "enable"

  tags = { Name = "${var.name_prefix}-tgw" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  vpc_id             = aws_vpc.this.id
  subnet_ids         = [aws_subnet.this.id]

  tags = { Name = "${var.name_prefix}-tgw-vpc" }
}

# ---------- Direct Connect gateway ----------
# Interconnect はこの DXGW に関連付ける（コンソールで手作業）
resource "aws_dx_gateway" "this" {
  name            = "${var.name_prefix}-dxgw"
  amazon_side_asn = var.dxgw_asn
}

resource "aws_dx_gateway_association" "tgw" {
  dx_gateway_id         = aws_dx_gateway.this.id
  associated_gateway_id = aws_ec2_transit_gateway.this.id

  # OCI 側に広告するプレフィックス。fault = dxgw_allowed_prefix_wrong のときは VPC と関係ない CIDR にする
  allowed_prefixes = [
    var.fault == "dxgw_allowed_prefix_wrong" ? "172.31.255.0/24" : var.vpc_cidr
  ]
}
