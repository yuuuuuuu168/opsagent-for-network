output "current_fault" {
  value = var.fault
}

output "subscription_id" {
  value = var.subscription_id
}

output "resource_group_id" {
  value = azurerm_resource_group.this.id
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "location" {
  value = var.location
}

output "gateway_id" {
  description = "Interconnect の回線を接続するゲートウェイ"
  value       = azurerm_virtual_network_gateway.this.id
}

output "vm_private_ip" {
  value = azurerm_linux_virtual_machine.this.private_ip_address
}

output "vm_admin_username" {
  value = var.admin_username
}
