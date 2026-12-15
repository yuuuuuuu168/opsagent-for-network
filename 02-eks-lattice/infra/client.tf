# 利用側 VPC のクライアント EC2。SSM で入って curl で Lattice のサービスを呼ぶ。

data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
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

resource "aws_iam_role" "client" {
  name               = "${var.name_prefix}-client-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "client_ssm" {
  role       = aws_iam_role.client.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "client" {
  name = "${var.name_prefix}-client-profile"
  role = aws_iam_role.client.name
}

resource "aws_security_group" "client" {
  name        = "${var.name_prefix}-client-sg"
  description = "Client EC2 (no inbound)"
  vpc_id      = aws_vpc.consumer.id
}

resource "aws_vpc_security_group_egress_rule" "client_all" {
  security_group_id = aws_security_group.client.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_instance" "client" {
  ami                    = data.aws_ssm_parameter.al2023_arm64.value
  instance_type          = var.client_instance_type
  subnet_id              = aws_subnet.consumer.id
  vpc_security_group_ids = [aws_security_group.client.id]
  iam_instance_profile   = aws_iam_instance_profile.client.name

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "${var.name_prefix}-client" }

  lifecycle {
    ignore_changes = [ami]
  }
}
