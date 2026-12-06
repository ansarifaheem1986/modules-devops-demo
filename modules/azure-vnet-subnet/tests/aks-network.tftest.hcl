mock_provider "azurerm" {}

run "creates_nsg_with_aks_subnet" {
  command = plan

  variables {
    name                 = "project-c-dev-subnet-01"
    resource_group_name  = "IACC-ProjectC-dev-rg-01"
    virtual_network_name = "project-c-dev-vnet-01"
    virtual_network_creation = {
      location      = "eastus"
      address_space = ["10.0.0.0/8"]
      tags          = {}
    }
    creation = {
      address_prefixes = ["10.0.0.0/16"]
    }
    network_security_group = {
      name = "projectc-dev-aks-nsg"
    }
  }

  assert {
    condition     = output.network_security_group_name == "projectc-dev-aks-nsg"
    error_message = "The module must expose the NSG associated with the subnet."
  }

  assert {
    condition     = output.name == "project-c-dev-subnet-01"
    error_message = "The module must preserve the configured subnet name."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.managed) == 1
    error_message = "The module must plan an NSG association for the AKS subnet."
  }

  assert {
    condition = (
      azurerm_network_security_rule.allow_public_http[0].source_address_prefix == "Internet" &&
      azurerm_network_security_rule.allow_public_http[0].destination_port_range == "80"
    )
    error_message = "Public ingress must allow HTTP on TCP port 80."
  }

  assert {
    condition = (
      azurerm_network_security_rule.allow_public_https[0].source_address_prefix == "Internet" &&
      azurerm_network_security_rule.allow_public_https[0].destination_port_range == "443"
    )
    error_message = "Public ingress must permit HTTPS on TCP port 443."
  }
}
