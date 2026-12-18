resource "azurerm_user_assigned_identity" "backend" {
  name                = "${var.lab_prefix}-backend-id"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

# Custom role for weak profile: intentionally grants Reader + listKeys + runCommand
# at Resource Group scope, without NSG write or RG delete permissions.
resource "azurerm_role_definition" "backend_weak_exercise" {
  name        = "${var.lab_prefix}-backend-weak-role-${random_string.suffix.result}"
  scope       = azurerm_resource_group.main.id
  description = "Intentionally over-privileged lab role for SSRF-to-IMDS exercise (Reader + storage listKeys + VM runCommand; no NSG write or RG delete)."

  permissions {
    actions = [
      "Microsoft.Resources/subscriptions/resourceGroups/read",
      "Microsoft.Compute/virtualMachines/read",
      "Microsoft.Compute/virtualMachines/instanceView/read",
      "Microsoft.Compute/virtualMachines/runCommand/action",
      "Microsoft.Network/networkInterfaces/read",
      "Microsoft.Network/networkSecurityGroups/read",
      "Microsoft.Storage/storageAccounts/read",
      "Microsoft.Storage/storageAccounts/listKeys/action",
      "Microsoft.DBforPostgreSQL/flexibleServers/read",
    ]
    not_actions = []
  }

  assignable_scopes = [
    azurerm_resource_group.main.id,
  ]
}

resource "azurerm_role_assignment" "backend_weak" {
  count              = local.is_weak ? 1 : 0
  scope              = azurerm_resource_group.main.id
  role_definition_id = azurerm_role_definition.backend_weak_exercise.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.backend.principal_id
}

# Hardened profile: least-privilege data-plane read-only access to the storage container only.
resource "azurerm_role_assignment" "backend_hardened_blob" {
  count                = local.is_hardened ? 1 : 0
  scope                = azurerm_storage_account.lab.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
}
