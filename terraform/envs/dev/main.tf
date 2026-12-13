locals {
  name_prefix = "${var.project}-${var.environment}"

  tags = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

module "network" {
  source = "../../modules/network"

  name_prefix = local.name_prefix
  location    = var.location
  admin_cidrs = var.admin_cidrs
  tags        = local.tags
}

locals {
  # Both sizes are free tier and share one 750-hour monthly pool (docs/adr/0001)
  vm_definitions = {
    app = { size = "Standard_B2ats_v2", identity_ids = [data.azurerm_user_assigned_identity.app.id] }
    # 4 GB: Grafana 13 + Prometheus + Loki don't fit in 1 GB (docs/adr/0008)
    monitoring = { size = "Standard_B2als_v2", identity_ids = [] }
  }

  vms = var.vms_enabled ? local.vm_definitions : {}
}

module "vm" {
  source   = "../../modules/vm"
  for_each = local.vms

  name                = "${local.name_prefix}-${each.key}"
  resource_group_name = module.network.resource_group_name
  location            = module.network.location
  subnet_id           = module.network.subnet_id
  size                = each.value.size
  identity_ids        = each.value.identity_ids
  ssh_public_key      = file(pathexpand(var.ssh_public_key_path))
  tags                = merge(local.tags, { role = each.key })

  # DevTestLab schedules are not offered in indiasouthcentral (docs/adr/0002)
  auto_shutdown_enabled = false
}

data "azurerm_client_config" "current" {}

# Created in the foundation layer (terraform/bootstrap/identity.tf)
data "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.project}-app"
  resource_group_name = "rg-${var.project}-shared"
}
