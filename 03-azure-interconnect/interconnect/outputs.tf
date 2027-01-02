output "circuit_id" {
  value = azapi_resource.circuit.id
}

output "circuit_state" {
  value = data.azapi_resource.circuit.output.properties.serviceProviderProvisioningState
}

output "aws_connection_id" {
  value = awscc_interconnect_connection.this.connection_id
}

output "aws_billing_tier" {
  value = awscc_interconnect_connection.this.billing_tier
}
