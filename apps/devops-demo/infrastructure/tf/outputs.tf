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

output "aks_id" {
  description = "AKS cluster resource ID, or null when AKS is not configured."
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

output "aks_user_node_pool_id" {
  description = "Linux user node pool resource ID, or null when AKS is not configured."
  value       = try(module.aks[0].user_node_pool_id, null)
}

output "aks_user_node_pool_name" {
  description = "Linux user node pool name, or null when AKS is not configured."
  value       = try(module.aks[0].user_node_pool_name, null)
}