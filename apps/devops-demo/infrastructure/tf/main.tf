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
}

module "aks" {
  source = "../../../../modules/azure-aks"
  count  = var.aks_settings == null ? 0 : 1

  name                = var.aks_settings.name
  resource_group_name = module.resource_groups[var.pep_defaults.resource_groups.default].name
  location            = module.resource_groups[var.pep_defaults.resource_groups.default].location
  dns_prefix          = var.aks_settings.dns_prefix
  kubernetes_version  = var.aks_settings.kubernetes_version
  system_node_pool    = var.aks_settings.system_node_pool
  user_node_pool      = var.aks_settings.user_node_pool
  tags                = var.pep_defaults.tags
}
