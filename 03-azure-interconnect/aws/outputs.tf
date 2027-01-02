output "current_fault" {
  value = var.fault
}

output "dx_gateway_id" {
  description = "Interconnect の作成時に指定する DXGW"
  value       = aws_dx_gateway.this.id
}

output "account_id" {
  description = "Azure 側の回線に指定する AWS アカウント ID"
  value       = aws_dx_gateway.this.owner_account_id
}

output "route_table_id" {
  value = aws_route_table.private.id
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "instance_id" {
  value = aws_instance.this.id
}

output "instance_private_ip" {
  value = aws_instance.this.private_ip
}

output "session_command" {
  value = "aws ssm start-session --region ${var.region} --target ${aws_instance.this.id}"
}
