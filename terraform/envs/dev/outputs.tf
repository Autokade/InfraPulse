output "resource_group_name" {
  value = module.network.resource_group_name
}

output "subnet_id" {
  value = module.network.subnet_id
}

output "nsg_name" {
  value = module.network.nsg_name
}

output "vms" {
  description = "Public and private IPs per VM role (empty when vms_enabled = false)."
  value = {
    for role, vm in module.vm : role => {
      public_ip  = vm.public_ip
      private_ip = vm.private_ip
    }
  }
}

output "admin_username" {
  value = "azureuser"
}

output "app_identity_client_id" {
  description = "Client ID the app VM uses to request tokens from its managed identity."
  value       = data.azurerm_user_assigned_identity.app.client_id
}

output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}
