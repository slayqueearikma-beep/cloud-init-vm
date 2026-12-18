resource "azurerm_dev_test_global_vm_shutdown_schedule" "frontend" {
  virtual_machine_id = azurerm_linux_virtual_machine.frontend.id
  location           = azurerm_resource_group.main.location
  enabled            = true

  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.timezone

  notification_settings {
    enabled = false
  }

  tags = local.common_tags
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "backend" {
  virtual_machine_id = azurerm_linux_virtual_machine.backend.id
  location           = azurerm_resource_group.main.location
  enabled            = true

  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.timezone

  notification_settings {
    enabled = false
  }

  tags = local.common_tags
}
