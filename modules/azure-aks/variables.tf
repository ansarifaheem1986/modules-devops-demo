variable "name" {
  description = "AKS cluster name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,62}$", var.name))
    error_message = "The AKS name must contain 1-63 lowercase letters, numbers, or hyphens and start with a letter or number."
  }
}

variable "resource_group_name" {
  description = "Existing resource group that will contain the AKS cluster."
  type        = string

  validation {
    condition     = length(trimspace(var.resource_group_name)) > 0
    error_message = "A resource group name is required."
  }
}

variable "location" {
  description = "Azure region for the AKS cluster."
  type        = string

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "An Azure location is required."
  }
}

variable "dns_prefix" {
  description = "DNS prefix used by the AKS-managed API server endpoint."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,43}[a-z0-9]$", var.dns_prefix))
    error_message = "The DNS prefix must be 3-45 lowercase letters, numbers, or hyphens, start with a letter, and end with a letter or number."
  }
}

variable "kubernetes_version" {
  description = "Optional Kubernetes version. When null, Azure selects its current default version."
  type        = string
  default     = null
}

variable "system_node_pool" {
  description = "Linux system node-pool configuration."
  type = object({
    name       = string
    vm_size    = string
    node_count = number
  })

  validation {
    condition = (
      can(regex("^[a-z][a-z0-9]{0,11}$", var.system_node_pool.name)) &&
      length(trimspace(var.system_node_pool.vm_size)) > 0 &&
      var.system_node_pool.node_count >= 1 &&
      floor(var.system_node_pool.node_count) == var.system_node_pool.node_count
    )
    error_message = "The Linux system node pool requires a valid short name, VM size, and positive whole-number node count."
  }
}

variable "user_node_pool" {
  description = "Linux user node-pool configuration."
  type = object({
    name       = string
    vm_size    = string
    node_count = number
    min_count  = number
    max_count  = number
  })

  validation {
    condition = (
      can(regex("^[a-z][a-z0-9]{0,11}$", var.user_node_pool.name)) &&
      length(trimspace(var.user_node_pool.vm_size)) > 0 &&
      var.user_node_pool.node_count >= 1 &&
      floor(var.user_node_pool.node_count) == var.user_node_pool.node_count &&
      var.user_node_pool.min_count >= 1 &&
      floor(var.user_node_pool.min_count) == var.user_node_pool.min_count &&
      var.user_node_pool.max_count >= var.user_node_pool.min_count &&
      floor(var.user_node_pool.max_count) == var.user_node_pool.max_count &&
      var.user_node_pool.node_count >= var.user_node_pool.min_count &&
      var.user_node_pool.node_count <= var.user_node_pool.max_count
    )
    error_message = "The Linux user node pool requires a valid short name and VM size, with whole-number node counts satisfying 1 <= min_count <= node_count <= max_count."
  }
}

variable "tags" {
  description = "Tags applied to the AKS cluster and node pools."
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "Existing subnet ID used by AKS nodes."
  type        = string

  validation {
    condition     = length(trimspace(var.subnet_id)) > 0
    error_message = "An AKS node subnet ID is required."
  }
}

variable "api_server_authorized_ip_ranges" {
  description = "CIDR ranges allowed to reach the public Kubernetes API endpoint."
  type        = list(string)

  validation {
    condition = (
      length(var.api_server_authorized_ip_ranges) > 0 &&
      alltrue([for cidr in var.api_server_authorized_ip_ranges : can(cidrhost(cidr, 0))])
    )
    error_message = "Provide at least one valid CIDR range for Kubernetes API access."
  }
}

variable "admin_principal_object_id" {
  description = "Microsoft Entra user or group object ID granted AKS RBAC Cluster Admin."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.admin_principal_object_id))
    error_message = "The cluster-admin principal must be a Microsoft Entra object ID in GUID format."
  }
}
