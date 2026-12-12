terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.9, < 5.0"
    }
  }

  # Storage location comes from backend.hcl (terraform init -backend-config=backend.hcl);
  # only the state file's name is set here.
  backend "azurerm" {
    key = "dev/terraform.tfstate"
  }
}

provider "azurerm" {
  features {}

  # Services are registered manually (see docs); skip slow auto-registration
  resource_provider_registrations = "none"
}
