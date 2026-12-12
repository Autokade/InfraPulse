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
