# Minimum versions this module needs. No upper bound and no provider block:
# the root configuration (e.g. envs/dev) pins exact ranges and configures the provider.
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.9"
    }
  }
}
