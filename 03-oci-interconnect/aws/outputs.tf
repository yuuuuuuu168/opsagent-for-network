output "current_fault" {
  value = var.fault
}

output "dx_gateway_id" {
  description = "Interconnect の作成時にこの DXGW を指定する"
  value       = aws_dx_gateway.this.id
}

output "transit_gateway_id" {
  value = aws_ec2_transit_gateway.this.id
}

output "vpc_id" {
  value = aws_vpc.this.id
}

output "instance_id" {
  value = aws_instance.this.id
}

output "instance_private_ip" {
  description = "OCI 側から curl / ping する宛先"
  value       = aws_instance.this.private_ip
}

output "session_command" {
  value = "aws ssm start-session --region ${var.region} --target ${aws_instance.this.id}"
}
