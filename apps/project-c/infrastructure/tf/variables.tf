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
    condition     = contains(["dev", "stage", "prod"], var.pep_defaults.environment)
    error_message = "project-c supports only dev, stage and prod."
  }
  validation {
    condition     = can(regex("^IACC-ProjectC-${var.pep_defaults.environment}-rg-[0-9]{2}$", var.pep_defaults.resource_groups.default))
    error_message = "The default resource group must follow IACC-ProjectC-<env>-rg-NN."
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

variable "subnet_settings" {
  description = "Optional virtual network and subnet to create in the selected environment's default resource group."
  type = object({
    name                          = string
    virtual_network_name          = string
    virtual_network_address_space = list(string)
    address_prefixes              = list(string)
    network_security_group_name   = string
  })
  default = null

  validation {
    condition = var.subnet_settings == null ? var.aks_settings == null : (
      length(trimspace(var.subnet_settings.name)) > 0 &&
      length(trimspace(var.subnet_settings.virtual_network_name)) > 0 &&
      length(trimspace(var.subnet_settings.network_security_group_name)) > 0 &&
      length(var.subnet_settings.virtual_network_address_space) > 0 &&
      alltrue([for prefix in var.subnet_settings.virtual_network_address_space : length(trimspace(prefix)) > 0]) &&
      length(var.subnet_settings.address_prefixes) > 0 &&
      alltrue([for prefix in var.subnet_settings.address_prefixes : length(trimspace(prefix)) > 0])
    )
    error_message = "Creating an AKS network requires a VNet, subnet, and NSG name plus non-empty address prefixes."
  }
}

variable "runner_settings" {
  description = "Private GitHub Actions runner configuration, or the shared runner egress IP reference for an AKS environment."
  type = object({
    create                = bool
    name                  = string
    resource_group_name   = string
    public_ip_name        = string
    virtual_network_name  = string
    subnet_address_prefix = string
    vm_size               = string
    admin_username        = string
    admin_ssh_public_key  = string
  })
  default = null

  validation {
    condition = var.runner_settings == null ? true : (
      length(trimspace(var.runner_settings.resource_group_name)) > 0 &&
      length(trimspace(var.runner_settings.public_ip_name)) > 0 &&
      (var.runner_settings.create ? (
        length(trimspace(var.runner_settings.name)) > 0 &&
        length(trimspace(var.runner_settings.virtual_network_name)) > 0 &&
        can(cidrnetmask(var.runner_settings.subnet_address_prefix)) &&
        length(trimspace(var.runner_settings.vm_size)) > 0 &&
        length(trimspace(var.runner_settings.admin_username)) > 0 &&
        can(regex("^(ssh-ed25519|ssh-rsa) ", trimspace(var.runner_settings.admin_ssh_public_key)))
      ) : true)
    )
    error_message = "Runner egress lookup requires a resource group and public IP name; creating the runner also requires its VNet, valid subnet CIDR, VM settings, username, and SSH public key."
  }
}

variable "aks_settings" {
  description = "Optional AKS cluster, node pools, API access ranges, and admin principal."
  type = object({
    name                         = string
    dns_prefix                   = string
    admin_principal_object_id    = string
    api_server_authorized_ranges = list(string)
    system_node_pool = object({
      name       = string
      vm_size    = string
      node_count = number
    })
    user_node_pool = object({
      name       = string
      vm_size    = string
      node_count = number
      min_count  = number
      max_count  = number
    })
  })
  default = null

  validation {
    condition = var.aks_settings == null ? true : (
      can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.aks_settings.admin_principal_object_id)) &&
      length(var.aks_settings.api_server_authorized_ranges) > 0 &&
      alltrue([for cidr in var.aks_settings.api_server_authorized_ranges : can(cidrhost(cidr, 0))])
    )
    error_message = "AKS requires a valid Entra admin object ID and at least one valid Kubernetes API authorized CIDR."
  }
}