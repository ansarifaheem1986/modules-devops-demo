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
