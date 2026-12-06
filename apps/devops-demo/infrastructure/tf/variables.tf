variable "pep_defaults" {
  description = "EDAP defaults generated from this app's confirmed environment configuration."
  type = object({
    app_prefix      = string
    project_code    = string
    environment     = string
    subscription_id = string
    resource_groups = map(string)
    tags            = map(string)
  })
  validation {
    condition     = contains(["dev", "qa", "stage", "prod"], var.pep_defaults.environment)
    error_message = "devops-demo supports only dev, qa, stage and prod."
  }
  validation {
    condition     = can(regex("^IACC-Devops-${var.pep_defaults.environment}-rg-[0-9]{2}$", var.pep_defaults.resource_groups.default))
    error_message = "The default resource group must follow IACC-Devops-<env>-rg-NN."
  }
}

variable "resource_group_settings" {
  description = "Explicit management settings keyed by resource group name."
  type = map(object({
    create   = bool
    location = string
    tags     = map(string)
  }))
  default = {}
}

variable "aks_settings" {
  description = "Optional AKS cluster and Linux system/user node-pool configuration."
  type = object({
    name               = string
    dns_prefix         = string
    kubernetes_version = optional(string)
    system_node_pool = object({
      name       = string
      vm_size    = string
      node_count = number
    })
    user_node_pool = object({
      name       = string
      vm_size    = string
      node_count = number
    })
  })
  default = null
}