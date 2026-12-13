variable "name" {
  description = "VM name, e.g. infrapulse-dev-app. Also used as the hostname."
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "size" {
  description = "VM size. B2ats_v2 is in the free tier (see docs/adr/0001)."
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "ssh_public_key" {
  description = "Public key content (not a path)."
  type        = string
}

variable "os_disk_type" {
  description = "Premium_LRS + 64 GB = P6, which is in the free tier."
  type        = string
  default     = "Premium_LRS"
}

variable "os_disk_size_gb" {
  type    = number
  default = 64
}

variable "swap_size_mb" {
  description = "Swap file size; the free-tier VMs only have 1 GB RAM."
  type        = number
  default     = 2048
}

variable "auto_shutdown_time" {
  description = "Daily shutdown time, HHMM."
  type        = string
  default     = "2330"
}

variable "auto_shutdown_timezone" {
  type    = string
  default = "India Standard Time"
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "auto_shutdown_enabled" {
  description = "Create a DevTestLab daily shutdown schedule. Not available in every region (e.g. indiasouthcentral)."
  type        = bool
  default     = true
}

variable "identity_ids" {
  description = "User-assigned managed identity IDs to attach (empty = none)."
  type        = list(string)
  default     = []
}
