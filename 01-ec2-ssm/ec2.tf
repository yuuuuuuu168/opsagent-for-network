data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# ---------- IAM ----------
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

# fault = iam_missing のときは SSM の権限を付けない（ネットワーク以外が原因の対照ケース）
resource "aws_iam_role_policy_attachment" "ssm_core" {
  count = var.fault == "iam_missing" ? 0 : 1

  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "instance" {
  name = "${var.name_prefix}-instance-profile"
  role = aws_iam_role.instance.name
}

# ---------- Security Group ----------
resource "aws_security_group" "instance" {
  name        = "${var.name_prefix}-instance-sg"
  description = "SG for SSM managed instance (no inbound)"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name_prefix}-instance-sg" }
}

resource "aws_vpc_security_group_egress_rule" "instance_https_to_endpoint" {
  count = var.fault == "instance_sg_egress" ? 0 : 1

  security_group_id            = aws_security_group.instance.id
  description                  = "HTTPS to SSM interface endpoints"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.endpoint.id
}

# ---------- EC2 ----------
resource "aws_instance" "this" {
  ami                    = data.aws_ssm_parameter.al2023_arm64.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.app.id
  vpc_security_group_ids = [aws_security_group.instance.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = { Name = "${var.name_prefix}-target" }

  # AMI の更新でインスタンスが作り直されないようにする
  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_vpc_endpoint.ssm]
}
