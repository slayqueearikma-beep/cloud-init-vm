resource "azurerm_storage_account" "lab" {
  name                            = local.storage_account_name
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  public_network_access_enabled   = true
  shared_access_key_enabled       = local.is_weak
  tags                            = local.common_tags

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
    ip_rules       = local.storage_allowed_ips
  }
}

resource "azurerm_storage_container" "lab_data" {
  name                  = local.storage_container
  storage_account_id    = azurerm_storage_account.lab.id
  container_access_type = "private"
}
