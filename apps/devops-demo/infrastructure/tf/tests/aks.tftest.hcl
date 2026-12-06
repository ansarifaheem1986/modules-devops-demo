mock_provider "azurerm" {}

run "creates_dev_aks_in_dev_resource_group" {
  command = plan

  variables {
    pep_defaults = {
      app_prefix      = "devops-demo"
      project_code    = "DEVOPS-DEMO"
      environment     = "dev"
      subscription_id = "00000000-0000-0000-0000-000000000000"
      resource_groups = {
        default = "IACC-Devops-dev-rg-01"
      }
      tags = {
        application = "devops-demo"
      }
    }

    resource_group_settings = {
      "IACC-Devops-dev-rg-01" = {
        create   = true
        location = "eastus"
        tags     = {}
      }
    }

    aks_settings = {
      name               = "devops-demo-dev-aks-01"
      dns_prefix         = "devops-demo-dev-aks"
      kubernetes_version = null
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
    }
  }

  assert {
    condition     = output.aks_name == "devops-demo-dev-aks-01"
    error_message = "The dev AKS cluster must use its configured name."
  }

  assert {
    condition     = output.aks_resource_group_name == "IACC-Devops-dev-rg-01"
    error_message = "The dev AKS cluster must be created in the dev resource group."
  }

  assert {
    condition     = output.aks_user_node_pool_name == "user"
    error_message = "The dev AKS cluster must include the configured Linux user node pool."
  }
}
