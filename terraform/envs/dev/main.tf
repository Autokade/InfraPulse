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
    app        = { size = "Standard_B2ats_v2" }
    monitoring = { size = "Standard_B2ats_v2" }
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
  ssh_public_key      = file(pathexpand(var.ssh_public_key_path))
  tags                = merge(local.tags, { role = each.key })

  # DevTestLab schedules are not offered in indiasouthcentral (docs/adr/0002)
  auto_shutdown_enabled = false
}
