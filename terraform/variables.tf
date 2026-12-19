variable "vm_size" {
  description = "Size of the Docker Swarm virtual machines"
  type        = string
  default     = "Standard_D2s_v3"
}

variable "admin_username" {
  description = "Administrator username"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key"
  type        = string
  default     = "~/.ssh/azure-docker-lab.pub"
}

variable "docker_nodes" {
  description = "Docker Swarm nodes and private IP addresses"

  type = map(string)

  default = {
    docker-manager  = "10.10.1.4"
    docker-worker-1 = "10.10.1.5"
    docker-worker-2 = "10.10.1.6"
  }
}

variable "allowed_public_ip" {
  description = "Authorized public IP address for SSH and web access"
  type        = string
}