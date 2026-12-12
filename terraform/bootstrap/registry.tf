# Long-lived shared resources that outlive the dev VMs
resource "azurerm_resource_group" "shared" {
  name     = "rg-${var.project}-shared"
  location = var.location
  tags     = merge(local.tags, { component = "shared" })
}

# Standard tier: included in the Azure for Students free services for 12 months
resource "azurerm_container_registry" "main" {
  #checkov:skip=CKV_AZURE_139:Public endpoint needed (laptop/Jenkins not in the VNet); private endpoints require Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_163:Defender scanning is paid; images are scanned with Trivy in the pipeline (ADR 0005)
  #checkov:skip=CKV_AZURE_164:Content trust requires Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_165:Geo-replication requires Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_166:Quarantine requires Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_167:Retention policy requires Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_233:Zone redundancy requires Premium (ADR 0005)
  #checkov:skip=CKV_AZURE_237:Dedicated data endpoints require Premium (ADR 0005)
  name                = "acr${var.project}${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  sku                 = "Standard"

  # No shared admin username/password: only Entra identities with roles can push/pull
  admin_enabled = false

  tags = merge(local.tags, { component = "registry" })
}

# Jenkins builds and pushes images
resource "azurerm_role_assignment" "jenkins_acr_push" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush"
  principal_id         = var.jenkins_sp_object_id
  principal_type       = "ServicePrincipal"
}

# You, for manual pushes and debugging
resource "azurerm_role_assignment" "admin_acr_push" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_client_config.current.object_id
}
