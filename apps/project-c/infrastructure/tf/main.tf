module "resource_groups" {
  source   = "../../../../modules/azure-resource-group"
  for_each = toset(values(var.pep_defaults.resource_groups))

  name = each.key
  creation = try(var.resource_group_settings[each.key].create, false) ? {
    location = var.resource_group_settings[each.key].location
    tags     = merge(var.pep_defaults.tags, var.resource_group_settings[each.key].tags)
  } : null
}

locals {
  pep_defaults = merge(var.pep_defaults, {
    resource_groups = {
      for alias, name in var.pep_defaults.resource_groups : alias => module.resource_groups[name].name
    }
  })

  runner_egress_ip = var.runner_settings == null ? null : (
    var.runner_settings.create
    ? module.github_runner[0].public_ip_address
    : data.azurerm_public_ip.github_runner_egress[0].ip_address
  )
}

module "subnet" {
  source = "../../../../modules/azure-vnet-subnet"
  count  = var.subnet_settings == null ? 0 : 1

  name                 = var.subnet_settings.name
  resource_group_name  = module.resource_groups[var.pep_defaults.resource_groups.default].name
  virtual_network_name = var.subnet_settings.virtual_network_name
  virtual_network_creation = {
    location      = module.resource_groups[var.pep_defaults.resource_groups.default].location
    address_space = var.subnet_settings.virtual_network_address_space
    tags          = var.pep_defaults.tags
  }
  creation = {
    address_prefixes = var.subnet_settings.address_prefixes
  }
  network_security_group = {
    name = var.subnet_settings.network_security_group_name
  }
}

data "azurerm_public_ip" "github_runner_egress" {
  count               = var.runner_settings == null || var.runner_settings.create ? 0 : 1
  name                = var.runner_settings.public_ip_name
  resource_group_name = var.runner_settings.resource_group_name
}

module "github_runner" {
  source = "../../../../modules/azure-github-runner"
  count  = var.runner_settings == null || !var.runner_settings.create ? 0 : 1

  name                  = var.runner_settings.name
  resource_group_name   = var.runner_settings.resource_group_name
  location              = module.resource_groups[var.pep_defaults.resource_groups.default].location
  virtual_network_name  = var.runner_settings.virtual_network_name
  subnet_address_prefix = var.runner_settings.subnet_address_prefix
  vm_size               = var.runner_settings.vm_size
  admin_username        = var.runner_settings.admin_username
  admin_ssh_public_key  = var.runner_settings.admin_ssh_public_key
  tags                  = var.pep_defaults.tags

  depends_on = [module.subnet]
}

# AKS is enabled only in Project C and uses this environment's created subnet.
module "aks" {
  source = "../../../../modules/azure-aks"
  count  = var.aks_settings == null ? 0 : 1

  name                      = var.aks_settings.name
  resource_group_name       = module.resource_groups[var.pep_defaults.resource_groups.default].name
  location                  = module.resource_groups[var.pep_defaults.resource_groups.default].location
  dns_prefix                = var.aks_settings.dns_prefix
  system_node_pool          = var.aks_settings.system_node_pool
  user_node_pool            = var.aks_settings.user_node_pool
  subnet_id                 = module.subnet[0].id
  admin_principal_object_id = var.aks_settings.admin_principal_object_id
  api_server_authorized_ip_ranges = concat(
    var.aks_settings.api_server_authorized_ranges,
    local.runner_egress_ip == null ? [] : ["${local.runner_egress_ip}/32"]
  )
  tags = var.pep_defaults.tags

  depends_on = [module.subnet]
}
