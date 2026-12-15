# Ops Agent が調査に使えるよう、両 VPC のフローログを CloudWatch Logs に出す
locals {
  flow_log_vpcs = {
    provider = aws_vpc.provider.id
    consumer = aws_vpc.consumer.id
  }
}

resource "aws_cloudwatch_log_group" "flow" {
  for_each = local.flow_log_vpcs

  name              = "/vpc/${var.name_prefix}/${each.key}/flow-logs"
  retention_in_days = var.flow_log_retention_days
}

data "aws_iam_policy_document" "flow_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "flow" {
  name               = "${var.name_prefix}-flow-logs-role"
  assume_role_policy = data.aws_iam_policy_document.flow_assume.json
}

data "aws_iam_policy_document" "flow" {
  statement {
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams",
    ]
    resources = [for g in aws_cloudwatch_log_group.flow : "${g.arn}:*"]
  }
}

resource "aws_iam_role_policy" "flow" {
  name   = "flow-logs"
  role   = aws_iam_role.flow.id
  policy = data.aws_iam_policy_document.flow.json
}

resource "aws_flow_log" "this" {
  for_each = local.flow_log_vpcs

  vpc_id                   = each.value
  traffic_type             = "ALL"
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.flow[each.key].arn
  iam_role_arn             = aws_iam_role.flow.arn
  max_aggregation_interval = 60
}
