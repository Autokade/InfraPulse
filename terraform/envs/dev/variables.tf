variable "project" {
  type    = string
  default = "infrapulse"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "location" {
  type    = string
  default = "indiasouthcentral"
}

variable "admin_cidrs" {
  description = "Your public IP(s) as CIDRs. Set via TF_VAR_admin_cidrs, never committed."
  type        = list(string)
}

variable "vms_enabled" {
  description = "Create the VMs. Off by default so a plain apply never starts paid or free-tier hours by accident."
  type        = bool
  default     = false
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/infrapulse_ed25519.pub"
}
