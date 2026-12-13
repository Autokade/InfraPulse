# Long-lived identity for the app VM. Created here (owner-run) because Jenkins
# cannot create role assignments; dev VMs only attach it (docs/adr/0007).
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.project}-app"
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  tags                = merge(local.tags, { component = "identity" })
}

# Pull-only access to the registry, nothing else
resource "azurerm_role_assignment" "app_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}
