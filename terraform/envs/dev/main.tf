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
