resource "azurerm_public_ip" "docker_pip" {
  for_each = var.docker_nodes

  name                = "pip-${each.key}"
  resource_group_name = azurerm_resource_group.docker_lab.name
  location            = azurerm_resource_group.docker_lab.location

  allocation_method = "Static"
  sku               = "Standard"
}

resource "azurerm_network_interface" "docker_nic" {
  for_each = var.docker_nodes

  name                = "nic-${each.key}"
  location            = azurerm_resource_group.docker_lab.location
  resource_group_name = azurerm_resource_group.docker_lab.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.docker_subnet.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value

    public_ip_address_id = azurerm_public_ip.docker_pip[each.key].id
  }
}

resource "azurerm_linux_virtual_machine" "docker_vm" {
  for_each = var.docker_nodes

  name                = each.key
  resource_group_name = azurerm_resource_group.docker_lab.name
  location            = azurerm_resource_group.docker_lab.location

  size                            = var.vm_size
  admin_username                  = var.admin_username
  disable_password_authentication = true

  network_interface_ids = [
    azurerm_network_interface.docker_nic[each.key].id
  ]

  custom_data = base64encode(
    file("${path.module}/../scripts/install-docker.sh")
  )

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts"
    version   = "latest"
  }
}

