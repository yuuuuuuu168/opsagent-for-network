# 費用を抑えるため NAT は使わず、ノードとクライアントはパブリックサブネットに置く（受信は SG で閉じる）

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# ---------- 提供側 VPC（EKS） ----------
resource "aws_vpc" "provider" {
  cidr_block           = var.provider_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-provider-vpc" }
}

resource "aws_internet_gateway" "provider" {
  vpc_id = aws_vpc.provider.id
  tags   = { Name = "${var.name_prefix}-provider-igw" }
}

resource "aws_subnet" "provider" {
  count = length(local.azs)

  vpc_id                  = aws_vpc.provider.id
  cidr_block              = cidrsubnet(var.provider_vpc_cidr, 8, count.index + 1)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name                     = "${var.name_prefix}-provider-${local.azs[count.index]}"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_route_table" "provider" {
  vpc_id = aws_vpc.provider.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.provider.id
  }

  tags = { Name = "${var.name_prefix}-provider-rt" }
}

resource "aws_route_table_association" "provider" {
  count = length(aws_subnet.provider)

  subnet_id      = aws_subnet.provider[count.index].id
  route_table_id = aws_route_table.provider.id
}

# ---------- 利用側 VPC（クライアント EC2） ----------
resource "aws_vpc" "consumer" {
  cidr_block           = var.consumer_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.name_prefix}-consumer-vpc" }
}

resource "aws_internet_gateway" "consumer" {
  vpc_id = aws_vpc.consumer.id
  tags   = { Name = "${var.name_prefix}-consumer-igw" }
}

resource "aws_subnet" "consumer" {
  vpc_id                  = aws_vpc.consumer.id
  cidr_block              = cidrsubnet(var.consumer_vpc_cidr, 8, 1)
  availability_zone       = local.azs[0]
  map_public_ip_on_launch = true

  tags = { Name = "${var.name_prefix}-consumer-${local.azs[0]}" }
}

resource "aws_route_table" "consumer" {
  vpc_id = aws_vpc.consumer.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.consumer.id
  }

  tags = { Name = "${var.name_prefix}-consumer-rt" }
}

resource "aws_route_table_association" "consumer" {
  subnet_id      = aws_subnet.consumer.id
  route_table_id = aws_route_table.consumer.id
}
