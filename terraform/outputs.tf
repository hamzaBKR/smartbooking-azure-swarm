output "public_ips" {
  description = "Public IP addresses of Docker nodes"

  value = {
    for name, pip in azurerm_public_ip.docker_pip :
    name => pip.ip_address
  }
}

output "private_ips" {
  description = "Private IP addresses of Docker nodes"

  value = {
    for name, nic in azurerm_network_interface.docker_nic :
    name => nic.private_ip_address
  }
}


output "ssh_commands" {
  description = "SSH commands for Docker nodes"

  value = {
    for name, pip in azurerm_public_ip.docker_pip :
    name => "ssh -i ~/.ssh/azure-docker-lab ${var.admin_username}@${pip.ip_address}"
  }
}