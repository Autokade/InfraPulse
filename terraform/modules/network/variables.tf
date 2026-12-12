variable "name_prefix" {
  description = "Prefix for resource names, e.g. infrapulse-dev."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "Address range of the virtual network."
  type        = list(string)
  default     = ["10.20.0.0/16"]
}

variable "subnet_prefix" {
  description = "Address range of the main subnet (must sit inside address_space)."
  type        = string
  default     = "10.20.1.0/24"
}

variable "admin_cidrs" {
  description = "IP ranges allowed to reach admin ports, e.g. [\"203.0.113.7/32\"]."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0
    error_message = "admin_cidrs must contain at least one CIDR; an empty list would lock you out."
  }
}

variable "admin_ports" {
  description = "Inbound ports opened to admin_cidrs only. Priority must be unique (100-4096)."
  type = map(object({
    port     = number
    priority = number
  }))
  default = {
    ssh = { port = 22, priority = 100 }
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
