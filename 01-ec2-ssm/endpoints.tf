locals {
  # fault = ssmmessages_endpoint_missing のときは ssmmessages を作らない
  ssm_endpoint_services = toset(
    var.fault == "ssmmessages_endpoint_missing"
    ? ["ssm", "ec2messages"]
    : ["ssm", "ssmmessages", "ec2messages"]
  )
}

# fault = endpoint_policy_deny のときは全アクションを拒否する。
# それ以外では全許可を明示する（policy に null を渡すと、前の Deny が残る可能性があるため）
data "aws_iam_policy_document" "endpoint" {
  statement {
    effect    = var.fault == "endpoint_policy_deny" ? "Deny" : "Allow"
    actions   = ["*"]
    resources = ["*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_security_group" "endpoint" {
  name        = "${var.name_prefix}-endpoint-sg"
  description = "SG for SSM interface endpoints"
  vpc_id      = aws_vpc.this.id

  tags = { Name = "${var.name_prefix}-endpoint-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_https_from_instance" {
  count = var.fault == "endpoint_sg_ingress" ? 0 : 1

  security_group_id            = aws_security_group.endpoint.id
  description                  = "HTTPS from SSM managed instance"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.instance.id
}

resource "aws_vpc_endpoint" "ssm" {
  for_each = local.ssm_endpoint_services

  vpc_id              = aws_vpc.this.id
  service_name        = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.endpoint.id]
  security_group_ids  = [aws_security_group.endpoint.id]
  private_dns_enabled = var.fault != "endpoint_private_dns_disabled"
  policy              = data.aws_iam_policy_document.endpoint.json

  tags = { Name = "${var.name_prefix}-${each.key}" }
}
