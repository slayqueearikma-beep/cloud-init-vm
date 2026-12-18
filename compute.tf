resource "random_password" "weak_ssh_password" {
  length  = 16
  special = false
}

resource "random_password" "jwt_secret" {
  length  = 32
  special = false
}

resource "azurerm_network_interface" "frontend" {
  name                = "${var.lab_prefix}-frontend-nic"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.frontend.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.frontend_private_ip
    public_ip_address_id          = azurerm_public_ip.frontend.id
  }
}

resource "azurerm_network_interface" "backend" {
  name                = "${var.lab_prefix}-backend-nic"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.backend.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.backend_private_ip
    public_ip_address_id          = length(azurerm_public_ip.backend) > 0 ? azurerm_public_ip.backend[0].id : null
  }
}

resource "azurerm_linux_virtual_machine" "frontend" {
  name                            = local.frontend_hostname
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  size                            = var.frontend_vm_size
  admin_username                  = var.admin_username
  admin_password                  = local.is_weak ? random_password.weak_ssh_password.result : null
  disable_password_authentication = local.is_weak ? false : true
  network_interface_ids           = [azurerm_network_interface.frontend.id]
  tags                            = local.common_tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = trimspace(var.ssh_public_key)
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init/frontend.yaml.tftpl", {
    vuln_profile        = var.vuln_profile
    admin_username      = var.admin_username
    app_repo_url        = var.app_repo_url
    app_repo_ref        = var.app_repo_ref
    juice_shop_port     = var.juice_shop_port
    dvwa_port           = var.dvwa_port
    fastapi_port        = var.fastapi_port
    auth_service_port   = var.auth_service_port
    backend_private_ip  = var.backend_private_ip
    frontend_private_ip = var.frontend_private_ip
    tester_ips_csv      = join(",", local.tester_bare_ips)
  }))

  depends_on = [
    azurerm_subnet_network_security_group_association.frontend,
  ]
}

resource "azurerm_linux_virtual_machine" "backend" {
  name                            = local.backend_hostname
  resource_group_name             = azurerm_resource_group.main.name
  location                        = azurerm_resource_group.main.location
  size                            = var.backend_vm_size
  admin_username                  = var.admin_username
  admin_password                  = local.is_weak ? random_password.weak_ssh_password.result : null
  disable_password_authentication = local.is_weak ? false : true
  network_interface_ids           = [azurerm_network_interface.backend.id]
  tags                            = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  admin_ssh_key {
    username   = var.admin_username
    public_key = trimspace(var.ssh_public_key)
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init/backend.yaml.tftpl", {
    vuln_profile         = var.vuln_profile
    admin_username       = var.admin_username
    app_repo_url         = var.app_repo_url
    app_repo_ref         = var.app_repo_ref
    fastapi_port         = var.fastapi_port
    auth_service_port    = var.auth_service_port
    docker_tcp_port      = local.docker_tcp_port
    frontend_subnet_cidr = var.frontend_subnet_cidr
    frontend_private_ip  = var.frontend_private_ip
    backend_private_ip   = var.backend_private_ip
    tester_ips_csv       = join(",", local.tester_bare_ips)
    postgres_fqdn        = azurerm_postgresql_flexible_server.main.fqdn
    postgres_db_name     = azurerm_postgresql_flexible_server_database.app.name
    postgres_admin       = local.postgres_admin
    postgres_admin_pw    = random_password.pg_admin.result
    postgres_app_pw      = local.is_weak ? "WeakAppPass123!" : random_password.pg_app_hardened.result
    storage_account_name = azurerm_storage_account.lab.name
    storage_container    = azurerm_storage_container.lab_data.name
    azure_client_id      = azurerm_user_assigned_identity.backend.client_id
    jwt_secret           = local.is_weak ? "weak-dev-jwt-secret" : random_password.jwt_secret.result
    db_init_script_b64 = base64encode(templatefile("${path.module}/cloud-init/database-init.sh.tftpl", {
      vuln_profile      = var.vuln_profile
      postgres_fqdn     = azurerm_postgresql_flexible_server.main.fqdn
      postgres_db_name  = azurerm_postgresql_flexible_server_database.app.name
      postgres_admin    = local.postgres_admin
      postgres_admin_pw = random_password.pg_admin.result
      postgres_app_pw   = local.is_weak ? "WeakAppPass123!" : random_password.pg_app_hardened.result
    }))
  }))

  depends_on = [
    azurerm_subnet_network_security_group_association.backend,
    azurerm_postgresql_flexible_server.main,
    azurerm_postgresql_flexible_server_database.app,
    azurerm_private_dns_zone_virtual_network_link.postgres,
  ]
}
