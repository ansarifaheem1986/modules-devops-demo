output "id" {
  description = "AKS cluster resource ID."
  value       = azurerm_kubernetes_cluster.main.id
}

output "name" {
  description = "AKS cluster name."
  value       = azurerm_kubernetes_cluster.main.name
}

output "resource_group_name" {
  description = "Resource group containing the AKS cluster."
  value       = azurerm_kubernetes_cluster.main.resource_group_name
}

output "control_plane_identity_resource_group_name" {
  description = "Resource group containing the AKS control-plane identity."
  value       = azurerm_user_assigned_identity.control_plane.resource_group_name
}

output "location" {
  description = "Azure region containing the AKS cluster."
  value       = azurerm_kubernetes_cluster.main.location
}

output "kubernetes_version" {
  description = "Kubernetes version selected for the cluster."
  value       = azurerm_kubernetes_cluster.main.kubernetes_version
}

output "user_node_pool_id" {
  description = "Resource ID of the Linux user node pool."
  value       = azurerm_kubernetes_cluster_node_pool.user.id
}

output "user_node_pool_name" {
  description = "Name of the Linux user node pool."
  value       = azurerm_kubernetes_cluster_node_pool.user.name
}

output "system_node_pool_os_sku" {
  description = "Operating system SKU of the Linux system node pool."
  value       = azurerm_kubernetes_cluster.main.default_node_pool[0].os_sku
}

output "user_node_pool_os_type" {
  description = "Operating system type of the user node pool."
  value       = azurerm_kubernetes_cluster_node_pool.user.os_type
}

output "kubernetes_cluster_admin_role_assignment_id" {
  description = "Role assignment granting the configured Entra principal AKS cluster-admin permissions."
  value       = azurerm_role_assignment.cluster_admin.id
}

output "kubernetes_cluster_user_role_assignment_id" {
  description = "Role assignment allowing the configured Entra principal to retrieve user kubeconfig credentials."
  value       = azurerm_role_assignment.cluster_user.id
}

output "api_server_authorized_ip_ranges" {
  description = "CIDR ranges allowed to connect to the public Kubernetes API; empty means no authorized-range restriction is configured."
  value       = try(azurerm_kubernetes_cluster.main.api_server_access_profile[0].authorized_ip_ranges, [])
}
