# Who is running Terraform (used to grant that identity access to the state)
data "azurerm_client_config" "current" {}

# Storage account names must be globally unique across all of Azure,
# so we add a random suffix
resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

locals {
  tags = {
    project    = var.project
    managed_by = "terraform"
    component  = "tfstate"
  }
}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-${var.project}-tfstate"
  location = var.location
  tags     = local.tags
}

resource "azurerm_storage_account" "tfstate" {
  #checkov:skip=CKV_AZURE_206:LRS is enough for small, versioned, soft-deleted state; GRS costs more (ADR 0003)
  #checkov:skip=CKV_AZURE_33:Queue service is not used
  #checkov:skip=CKV_AZURE_59:Public endpoint protected by Entra-only auth; an IP allowlist would break on a dynamic home IP (ADR 0003)
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys; a customer-managed key needs Key Vault and has no requirement here (ADR 0003)
  #checkov:skip=CKV2_AZURE_33:Private endpoint is paid and the laptop is not inside the VNet (ADR 0003)
  name                     = "st${var.project}tf${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.tfstate.name
  location                 = azurerm_resource_group.tfstate.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false

  # Entra ID only: no account keys, and the portal defaults to Entra too
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true

  # Any SAS that does get created expires after one day
  sas_policy {
    expiration_period = "01.00:00:00"
    expiration_action = "Log"
  }

  # Lets you recover an older or deleted state file if something goes wrong
  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 7
    }

    container_delete_retention_policy {
      days = 7
    }
  }

  tags = local.tags
}

resource "azurerm_storage_container" "tfstate" {
  #checkov:skip=CKV2_AZURE_21:Blob read logging needs a paid log destination; revisit in the observability phase (ADR 0003)
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# Lets your Azure identity read and write state using your login
# (Entra ID) instead of the storage account's shared access keys
resource "azurerm_role_assignment" "state_access" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}
