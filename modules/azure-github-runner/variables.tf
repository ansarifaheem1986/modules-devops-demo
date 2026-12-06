variable "name" {
  description = "Prefix used for the runner VM, network interface, subnet, and NSG names."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{1,39}$", var.name))
    error_message = "The runner name must contain 2-40 letters, numbers, or hyphens and start with a letter or number."
  }
}

variable "resource_group_name" {
  description = "Existing resource group for the private runner and its networking resources."
  type        = string
}

variable "location" {
  description = "Azure region for the private runner."
  type        = string
}

variable "virtual_network_name" {
  description = "Existing Project C virtual network in which to create a dedicated runner subnet."
  type        = string
}

variable "subnet_address_prefix" {
  description = "Non-overlapping IPv4 prefix for the private runner subnet."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.subnet_address_prefix))
    error_message = "The runner subnet address prefix must be a valid IPv4 CIDR."
  }
}

variable "vm_size" {
  description = "Azure VM size for the self-hosted GitHub Actions runner."
  type        = string
}

variable "admin_username" {
  description = "Linux VM administrator account name."
  type        = string

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.admin_username))
    error_message = "The runner VM admin username must be a valid Linux account name."
  }
}

variable "admin_ssh_public_key" {
  description = "Public SSH key used to access the private runner VM. Never provide a private key."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa) ", trimspace(var.admin_ssh_public_key)))
    error_message = "Provide an OpenSSH ssh-ed25519 or ssh-rsa public key."
  }
}

variable "tags" {
  description = "Azure tags applied to runner resources."
  type        = map(string)
  default     = {}
}
