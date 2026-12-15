resource "azurerm_virtual_network" "docker_vnet" {
  name                = "vnet-docker"
  address_space       = ["10.10.0.0/16"]
  location            = azurerm_resource_group.docker_lab.location
  resource_group_name = azurerm_resource_group.docker_lab.name
}

resource "azurerm_subnet" "docker_subnet" {
  name                 = "subnet-docker"
  resource_group_name  = azurerm_resource_group.docker_lab.name
  virtual_network_name = azurerm_virtual_network.docker_vnet.name
  address_prefixes     = ["10.10.1.0/24"]
}