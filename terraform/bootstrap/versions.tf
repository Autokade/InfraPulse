terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.9, < 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}

  # We register the Azure services we use ourselves (see README); skip the slow automatic registration
  resource_provider_registrations = "none"

  # Shared keys are disabled on the state account; use Entra ID for storage calls
  storage_use_azuread = true
  # subscription_id comes from the ARM_SUBSCRIPTION_ID environment variable
}
