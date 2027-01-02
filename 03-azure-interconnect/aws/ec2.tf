data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# ---------- SSM Session Manager ----------
# インターネットに出られない EC2 を SSM で操作するための VPC エンドポイント
# ec2messages は SSM Agent 3.3.40.0 以降では不要なので作らない
resource "aws_security_group" "endpoint" {
  name        = "${var.name_prefix}-endpoint-sg"
  description = "VPC endpoints for SSM"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name_prefix}-endpoint-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_https" {
  security_group_id            = aws_security_group.endpoint.id
  description                  = "HTTPS from test instance"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.instance.id
}

resource "aws_vpc_endpoint" "ssm" {
  for_each = toset(["ssm", "ssmmessages"])

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private.id]
  security_group_ids  = [aws_security_group.endpoint.id]
  private_dns_enabled = true

  tags = { Name = "${var.name_prefix}-${each.key}" }
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = "${var.name_prefix}-instance-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "instance" {
  name = "${var.name_prefix}-instance-profile"
  role = aws_iam_role.instance.name
}

# ---------- EC2 ----------
resource "aws_security_group" "instance" {
  name        = "${var.name_prefix}-instance-sg"
  description = "AWS side test instance"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name_prefix}-instance-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "ssh_from_azure" {
  count = var.fault == "ec2_sg_blocks_azure" ? 0 : 1

  security_group_id = aws_security_group.instance.id
  description       = "SSH from Azure VNet"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.azure_vnet_cidr
}

resource "aws_vpc_security_group_ingress_rule" "icmp_from_azure" {
  count = var.fault == "ec2_sg_blocks_azure" ? 0 : 1

  security_group_id = aws_security_group.instance.id
  description       = "ICMP from Azure VNet"
  ip_protocol       = "icmp"
  from_port         = -1
  to_port           = -1
  cidr_ipv4         = var.azure_vnet_cidr
}

resource "aws_vpc_security_group_egress_rule" "to_azure" {
  security_group_id = aws_security_group.instance.id
  description       = "All traffic to Azure VNet"
  ip_protocol       = "-1"
  cidr_ipv4         = var.azure_vnet_cidr
}

resource "aws_vpc_security_group_egress_rule" "to_endpoint" {
  security_group_id            = aws_security_group.instance.id
  description                  = "HTTPS to VPC endpoints for SSM"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.endpoint.id
}

resource "aws_instance" "this" {
  ami                    = data.aws_ssm_parameter.al2023_arm64.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.instance.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "${var.name_prefix}-ec2" }

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [
    aws_vpc_endpoint.ssm,
    aws_iam_role_policy_attachment.ssm,
    aws_vpc_security_group_egress_rule.to_endpoint,
    aws_vpc_security_group_ingress_rule.endpoint_https,
  ]
}

# エンドポイントの作成直後は SSM Agent が接続できず、自動の再試行でつながるまで数分かかる。
# Session Manager で入れるようになってから apply を終える
resource "terraform_data" "wait_for_ssm" {
  triggers_replace = aws_instance.this.id

  provisioner "local-exec" {
    command = <<-EOT
      for i in $(seq 1 60); do
        status=$(aws ssm get-connection-status --region "$REGION" --target "$INSTANCE_ID" --query Status --output text) || exit 1
        [ "$status" = "connected" ] && exit 0
        sleep 10
      done
      echo "10 分待っても SSM に接続できませんでした" >&2
      exit 1
    EOT

    environment = {
      REGION      = var.region
      INSTANCE_ID = aws_instance.this.id
    }
  }
}
