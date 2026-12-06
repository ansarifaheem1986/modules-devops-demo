output "public_ip_address" {
  description = "Static NAT Gateway egress address to add to each AKS API-server allowlist."
  value       = azurerm_public_ip.egress.ip_address
}

output "private_ip_address" {
  description = "Private IP address of the self-hosted runner VM."
  value       = azurerm_network_interface.runner.private_ip_address
}

output "vm_name" {
  description = "Private self-hosted runner VM name."
  value       = azurerm_linux_virtual_machine.runner.name
}

output "resource_group_name" {
  description = "Resource group containing the private runner."
  value       = azurerm_linux_virtual_machine.runner.resource_group_name
}
