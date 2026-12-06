output "resource_group_name" {
  description = "App-owned resource group."
  value       = local.pep_defaults.resource_groups.default
}

output "resource_group_id" {
  description = "App-owned resource group ID."
  value       = module.resource_groups[var.pep_defaults.resource_groups.default].id
}

output "resource_group_location" {
  description = "App-owned resource group region."
  value       = module.resource_groups[var.pep_defaults.resource_groups.default].location
}

output "subnet_id" {
  description = "Created subnet ID, or null when no subnet is configured."
  value       = try(module.subnet[0].id, null)
}

output "subnet_name" {
  description = "Created subnet name, or null when no subnet is configured."
  value       = try(module.subnet[0].name, null)
}

output "subnet_resource_group_name" {
  description = "Resource group containing the subnet, or null when no subnet is configured."
  value       = try(module.subnet[0].resource_group_name, null)
}

output "subnet_address_prefixes" {
  description = "Created subnet address prefixes, or null when no subnet is configured."
  value       = try(module.subnet[0].address_prefixes, null)
}

output "virtual_network_id" {
  description = "Created virtual network ID, or null when no subnet is configured."
  value       = try(module.subnet[0].virtual_network_id, null)
}

output "virtual_network_name" {
  description = "Created virtual network name, or null when no subnet is configured."
  value       = try(module.subnet[0].virtual_network_name, null)
}

output "virtual_network_address_space" {
  description = "Created virtual network address space, or null when no subnet is configured."
  value       = try(module.subnet[0].virtual_network_address_space, null)
}

output "network_security_group_id" {
  description = "AKS subnet NSG ID, or null when no subnet is configured."
  value       = try(module.subnet[0].network_security_group_id, null)
}

output "network_security_group_name" {
  description = "AKS subnet NSG name, or null when no subnet is configured."
  value       = try(module.subnet[0].network_security_group_name, null)
}

output "network_security_group_resource_group_name" {
  description = "Resource group containing the AKS subnet NSG, or null when no subnet is configured."
  value       = try(module.subnet[0].network_security_group_resource_group_name, null)
}

output "virtual_network_resource_group_name" {
  description = "Resource group containing the AKS VNet, or null when no subnet is configured."
  value       = try(module.subnet[0].virtual_network_resource_group_name, null)
}

output "aks_id" {
  description = "AKS cluster ID, or null when AKS is not configured."
  value       = try(module.aks[0].id, null)
}

output "aks_name" {
  description = "AKS cluster name, or null when AKS is not configured."
  value       = try(module.aks[0].name, null)
}

output "aks_resource_group_name" {
  description = "Resource group containing AKS, or null when AKS is not configured."
  value       = try(module.aks[0].resource_group_name, null)
}

output "aks_control_plane_identity_resource_group_name" {
  description = "Resource group containing the AKS control-plane identity, or null when AKS is not configured."
  value       = try(module.aks[0].control_plane_identity_resource_group_name, null)
}

output "aks_cluster_admin_role_assignment_id" {
  description = "AKS cluster-admin role assignment ID, or null when AKS is not configured."
  value       = try(module.aks[0].kubernetes_cluster_admin_role_assignment_id, null)
}

output "aks_cluster_user_role_assignment_id" {
  description = "AKS cluster-user role assignment ID, or null when AKS is not configured."
  value       = try(module.aks[0].kubernetes_cluster_user_role_assignment_id, null)
}

output "github_runner_private_ip" {
  description = "Private IP of the shared GitHub Actions runner VM, or null in environments that only reference its egress IP."
  value       = try(module.github_runner[0].private_ip_address, null)
}

output "github_runner_egress_ip" {
  description = "Static NAT IP allowed to access the public AKS API."
  value       = local.runner_egress_ip
}

output "aks_api_server_authorized_ip_ranges" {
  description = "Configured public AKS API allowlist, including the shared runner egress IP when configured."
  value       = try(module.aks[0].api_server_authorized_ip_ranges, null)
}