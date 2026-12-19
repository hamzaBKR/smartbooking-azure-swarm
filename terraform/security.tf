resource "azurerm_network_security_group" "docker_nsg" {
  name                = "nsg-docker"
  location            = azurerm_virtual_network.docker_vnet.location
  resource_group_name = azurerm_resource_group.docker_lab.name
}

resource "azurerm_network_security_rule" "allow_ssh" {
  name                        = "nsg-docker-ssh"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefix       = var.allowed_public_ip
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}


resource "azurerm_network_security_rule" "allow_swarm" {
  name                        = "nsg-docker-swarm"
  priority                    = 110
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "2377"
  source_address_prefix       = "10.10.1.0/24"
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}


resource "azurerm_network_security_rule" "allow_discovery_tcp" {
  name                        = "nsg-docker-discovery-tcp"
  priority                    = 120
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "7946"
  source_address_prefix       = "10.10.1.0/24"
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}


resource "azurerm_network_security_rule" "allow_discovery_udp" {
  name                        = "nsg-docker-discovery-udp"
  priority                    = 130
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Udp"
  source_port_range           = "*"
  destination_port_range      = "7946"
  source_address_prefix       = "10.10.1.0/24"
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}


resource "azurerm_network_security_rule" "allow_overlay" {
  name                        = "nsg-docker-overlay"
  priority                    = 140
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Udp"
  source_port_range           = "*"
  destination_port_range      = "4789"
  source_address_prefix       = "10.10.1.0/24"
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}


resource "azurerm_network_security_rule" "allow_web" {
  name                        = "nsg-docker-web"
  priority                    = 150
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "9000"
  source_address_prefix       = var.allowed_public_ip
  destination_address_prefix  = "10.10.1.0/24"
  resource_group_name         = azurerm_resource_group.docker_lab.name
  network_security_group_name = azurerm_network_security_group.docker_nsg.name
}

resource "azurerm_subnet_network_security_group_association" "docker_nsg_association" {
  subnet_id                 = azurerm_subnet.docker_subnet.id
  network_security_group_id = azurerm_network_security_group.docker_nsg.id
}
