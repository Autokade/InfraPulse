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

variable "jenkins_sp_object_id" {
  description = "Object ID of the Jenkins service principal (az ad sp list --display-name sp-infrapulse-jenkins --query '[0].id' -o tsv)."
  type        = string
}
