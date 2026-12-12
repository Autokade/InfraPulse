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
