mock_provider "azurerm" {}

run "creates_linux_system_and_user_pools" {
  command = plan

  variables {
    name                = "devops-demo-dev-aks-01"
    resource_group_name = "IACC-Devops-dev-rg-01"
    location            = "eastus"
    dns_prefix          = "devops-demo-dev-aks"
    system_node_pool = {
      name       = "system"
      vm_size    = "Standard_D2s_v5"
      node_count = 1
    }
    user_node_pool = {
      name       = "user"
      vm_size    = "Standard_D2s_v5"
      node_count = 1
    }
    tags = {
      application = "devops-demo"
    }
  }

  assert {
    condition     = output.name == "devops-demo-dev-aks-01"
    error_message = "The module must expose the configured AKS cluster name."
  }

  assert {
    condition     = output.resource_group_name == "IACC-Devops-dev-rg-01"
    error_message = "The cluster must be created in the configured resource group."
  }

  assert {
    condition     = output.system_node_pool_os_sku == "Ubuntu"
    error_message = "The default system node pool must use the Ubuntu Linux OS SKU."
  }

  assert {
    condition     = output.user_node_pool_os_type == "Linux"
    error_message = "The additional user node pool must use Linux."
  }

  assert {
    condition     = output.user_node_pool_name == "user"
    error_message = "The module must create the configured user node pool."
  }
}
