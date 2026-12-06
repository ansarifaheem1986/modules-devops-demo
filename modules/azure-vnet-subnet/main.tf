data "azurerm_virtual_network" "parent" {
  count               = var.virtual_network_creation == null ? 1 : 0
  name                = var.virtual_network_name
  resource_group_name = var.resource_group_name
}

resource "azurerm_virtual_network" "managed" {
  count               = var.virtual_network_creation == null ? 0 : 1
  name                = var.virtual_network_name
  resource_group_name = var.resource_group_name
  location            = var.virtual_network_creation.location
  address_space       = var.virtual_network_creation.address_space
  tags                = var.virtual_network_creation.tags
}

data "azurerm_subnet" "existing" {
  count                = var.creation == null ? 1 : 0
  name                 = var.name
  resource_group_name  = var.resource_group_name
  virtual_network_name = var.virtual_network_creation == null ? data.azurerm_virtual_network.parent[0].name : azurerm_virtual_network.managed[0].name
}

resource "azurerm_subnet" "managed" {
  count                = var.creation == null ? 0 : 1
  name                 = var.name
  resource_group_name  = var.resource_group_name
  virtual_network_name = var.virtual_network_creation == null ? data.azurerm_virtual_network.parent[0].name : azurerm_virtual_network.managed[0].name
  address_prefixes     = var.creation == null ? [] : var.creation.address_prefixes

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_network_security_group" "managed" {
  count               = var.network_security_group == null ? 0 : 1
  name                = var.network_security_group.name
  location            = var.virtual_network_creation == null ? data.azurerm_virtual_network.parent[0].location : azurerm_virtual_network.managed[0].location
  resource_group_name = var.resource_group_name
  tags                = var.virtual_network_creation == null ? {} : var.virtual_network_creation.tags
}

resource "azurerm_network_security_rule" "allow_azure_load_balancer" {
  count                       = var.network_security_group == null ? 0 : 1
  name                        = "Allow-AzureLoadBalancer"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "AzureLoadBalancer"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.managed[0].name
}

resource "azurerm_network_security_rule" "allow_virtual_network" {
  count                       = var.network_security_group == null ? 0 : 1
  name                        = "Allow-VirtualNetwork"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "VirtualNetwork"
  destination_address_prefix  = "VirtualNetwork"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.managed[0].name
}

resource "azurerm_network_security_rule" "allow_public_http" {
  count                       = var.network_security_group == null ? 0 : 1
  name                        = "Allow-Public-HTTP"
  priority                    = 120
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "80"
  source_address_prefix       = "Internet"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.managed[0].name
}

resource "azurerm_network_security_rule" "allow_public_https" {
  count                       = var.network_security_group == null ? 0 : 1
  name                        = "Allow-Public-HTTPS"
  priority                    = 130
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "443"
  source_address_prefix       = "Internet"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.managed[0].name
}

resource "azurerm_subnet_network_security_group_association" "managed" {
  count                     = var.network_security_group == null ? 0 : 1
  subnet_id                 = azurerm_subnet.managed[0].id
  network_security_group_id = azurerm_network_security_group.managed[0].id
}
