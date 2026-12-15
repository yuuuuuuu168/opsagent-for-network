output "current_fault" {
  value = var.fault
}

output "region" {
  value = var.region
}

output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "provider_vpc_id" {
  value = aws_vpc.provider.id
}

output "consumer_vpc_id" {
  value = aws_vpc.consumer.id
}

output "service_network_name" {
  value = aws_vpclattice_service_network.this.name
}

output "service_network_id" {
  value = aws_vpclattice_service_network.this.id
}

output "controller_namespace" {
  value = local.controller_namespace
}

output "controller_service_account" {
  value = local.controller_service_account
}

output "client_instance_id" {
  value = aws_instance.client.id
}

output "client_session_command" {
  value = "aws ssm start-session --region ${var.region} --target ${aws_instance.client.id}"
}
