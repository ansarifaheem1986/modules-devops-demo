mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
    }
  }

  mock_data "azurerm_public_ip" {
    defaults = {
      ip_address = "203.0.113.20"
    }
  }
}

run "all_dev_project_resources_use_dev_resource_group" {
  command = plan

  variables {
    pep_defaults = {
      app_prefix      = "project-c"
      project_code    = "PROJECT-C"
      environment     = "dev"
      subscription_id = "00000000-0000-0000-0000-000000000000"
      resource_groups = {
        default = "IACC-ProjectC-dev-rg-01"
      }
      tags = {
        application = "project-c"
      }
    }

    resource_group_settings = {
      "IACC-ProjectC-dev-rg-01" = {
        create   = true
        location = "eastus"
        tags     = {}
      }
    }

    subnet_settings = {
      name                          = "projectc-subnet-01"
      virtual_network_name          = "projectc-vnet-01"
      virtual_network_address_space = ["10.0.0.0/8"]
      address_prefixes              = ["10.0.0.0/16"]
      network_security_group_name   = "projectc-dev-aks-nsg"
    }

    runner_settings = {
      create                = false
      name                  = ""
      resource_group_name   = "IACC-ProjectC-dev-rg-01"
      public_ip_name        = "projectc-gh-runner-nat-pip"
      virtual_network_name  = ""
      subnet_address_prefix = ""
      vm_size               = ""
      admin_username        = ""
      admin_ssh_public_key  = ""
    }

    aks_settings = {
      name                         = "projectc-dev-aks-01"
      dns_prefix                   = "projectc-dev-aks"
      admin_principal_object_id    = "da45dc58-166f-4dde-a109-775375cf65c3"
      api_server_authorized_ranges = ["68.201.190.123/32"]
      system_node_pool = {
        name       = "system"
        vm_size    = "Standard_D2s_v5"
        node_count = 1
      }
      user_node_pool = {
        name       = "user"
        vm_size    = "Standard_D2s_v5"
        node_count = 1
        min_count  = 1
        max_count  = 2
      }
    }
  }

  assert {
    condition     = output.resource_group_name == "IACC-ProjectC-dev-rg-01"
    error_message = "The Project C dev root resource group must match the dev configuration."
  }

  assert {
    condition = (
      output.subnet_resource_group_name == output.resource_group_name &&
      output.virtual_network_resource_group_name == output.resource_group_name &&
      output.network_security_group_resource_group_name == output.resource_group_name
    )
    error_message = "The dev VNet, subnet, and NSG must all be placed in IACC-ProjectC-dev-rg-01."
  }

  assert {
    condition = (
      output.aks_resource_group_name == output.resource_group_name &&
      output.aks_control_plane_identity_resource_group_name == output.resource_group_name
    )
    error_message = "The dev AKS cluster and its control-plane identity must be placed in IACC-ProjectC-dev-rg-01."
  }

  assert {
    condition     = contains(output.aks_api_server_authorized_ip_ranges, "203.0.113.20/32")
    error_message = "The shared runner NAT egress IP must be included in the public AKS API allowlist."
  }
}
