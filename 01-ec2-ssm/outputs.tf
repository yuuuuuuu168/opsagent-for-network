output "current_fault" {
  value = var.fault
}

output "instance_id" {
  value = aws_instance.this.id
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "ssm_endpoints" {
  value = { for k, v in aws_vpc_endpoint.ssm : k => v.id }
}

output "start_session_command" {
  value = "aws ssm start-session --region ${var.region} --target ${aws_instance.this.id}"
}

output "check_ping_status_command" {
  value = "aws ssm describe-instance-information --region ${var.region} --filters Key=InstanceIds,Values=${aws_instance.this.id} --query 'InstanceInformationList[0].PingStatus'"
}
