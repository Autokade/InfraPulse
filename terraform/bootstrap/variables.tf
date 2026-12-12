variable "project" {
  description = "Short project name, used in resource names and tags."
  type        = string
  default     = "infrapulse"
}

variable "location" {
  description = "Azure region (see docs/adr/0001)."
  type        = string
  default     = "indiasouthcentral"
}
