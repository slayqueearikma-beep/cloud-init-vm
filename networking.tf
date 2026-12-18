resource "azurerm_virtual_network" "main" {
  name                = "${var.lab_prefix}-vnet"
  address_space       = var.vnet_address_space
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

resource "azurerm_subnet" "frontend" {
  name                 = "FrontendSubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [var.frontend_subnet_cidr]
}

resource "azurerm_subnet" "backend" {
  name                 = "BackendSubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [var.backend_subnet_cidr]
}

resource "azurerm_subnet" "database" {
  name                 = "DatabaseSubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = [var.database_subnet_cidr]

  delegation {
    name = "postgresql-flexible-server"

    service_delegation {
      name = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

# ==============================================================================
# Public IPs
# ==============================================================================

resource "azurerm_public_ip" "frontend" {
  name                = "${var.lab_prefix}-frontend-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

resource "azurerm_public_ip" "backend" {
  count               = local.is_weak || local.ssh_enabled ? 1 : 0
  name                = "${var.lab_prefix}-backend-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.common_tags
}

# ==============================================================================
# Network Security Groups
# ==============================================================================

resource "azurerm_network_security_group" "frontend" {
  name                = "${var.lab_prefix}-frontend-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  security_rule {
    name                       = "AllowTesterHTTP"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefixes    = var.tester_ips
    destination_address_prefix = var.frontend_subnet_cidr
  }

  security_rule {
    name                       = "AllowTesterHTTPS"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefixes    = var.tester_ips
    destination_address_prefix = var.frontend_subnet_cidr
  }

  dynamic "security_rule" {
    for_each = local.is_weak ? [1] : []
    content {
      name                       = "AllowTesterJuiceShopWeak"
      priority                   = 120
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(var.juice_shop_port)
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.frontend_subnet_cidr
    }
  }

  dynamic "security_rule" {
    for_each = local.is_weak ? [1] : []
    content {
      name                       = "AllowTesterDVWAWeak"
      priority                   = 130
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(var.dvwa_port)
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.frontend_subnet_cidr
    }
  }

  dynamic "security_rule" {
    for_each = local.ssh_enabled ? [1] : []
    content {
      name                       = "AllowTesterSSH"
      priority                   = 140
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "22"
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.frontend_subnet_cidr
    }
  }

  # Explicit deny before Azure default rules (65000 AllowVnetInBound, 65001 AllowAzureLoadBalancerInBound)
  security_rule {
    name                       = "DenyAllOtherInbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "backend" {
  name                = "${var.lab_prefix}-backend-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  security_rule {
    name                       = "AllowFrontendFastAPI"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.fastapi_port)
    source_address_prefix      = var.frontend_subnet_cidr
    destination_address_prefix = var.backend_subnet_cidr
  }

  security_rule {
    name                       = "AllowFrontendAuthService"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.auth_service_port)
    source_address_prefix      = var.frontend_subnet_cidr
    destination_address_prefix = var.backend_subnet_cidr
  }

  dynamic "security_rule" {
    for_each = local.is_weak ? [1] : []
    content {
      name                       = "AllowTesterFastAPIWeak"
      priority                   = 120
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(var.fastapi_port)
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.backend_subnet_cidr
    }
  }

  dynamic "security_rule" {
    for_each = local.is_weak ? [1] : []
    content {
      name                       = "AllowTesterAuthServiceWeak"
      priority                   = 130
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(var.auth_service_port)
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.backend_subnet_cidr
    }
  }

  dynamic "security_rule" {
    for_each = local.is_weak ? [1] : []
    content {
      name                       = "AllowTesterDockerTCPWeak"
      priority                   = 140
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(local.docker_tcp_port)
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.backend_subnet_cidr
    }
  }

  dynamic "security_rule" {
    for_each = local.ssh_enabled ? [1] : []
    content {
      name                       = "AllowTesterSSH"
      priority                   = 150
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "22"
      source_address_prefixes    = var.tester_ips
      destination_address_prefix = var.backend_subnet_cidr
    }
  }

  security_rule {
    name                       = "DenyAllOtherInbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "database" {
  name                = "${var.lab_prefix}-database-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  security_rule {
    name                       = "AllowBackendPostgreSQL"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5432"
    source_address_prefix      = var.backend_subnet_cidr
    destination_address_prefix = var.database_subnet_cidr
  }

  security_rule {
    name                       = "DenyAllOtherInbound"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "frontend" {
  subnet_id                 = azurerm_subnet.frontend.id
  network_security_group_id = azurerm_network_security_group.frontend.id
}

resource "azurerm_subnet_network_security_group_association" "backend" {
  subnet_id                 = azurerm_subnet.backend.id
  network_security_group_id = azurerm_network_security_group.backend.id
}

resource "azurerm_subnet_network_security_group_association" "database" {
  subnet_id                 = azurerm_subnet.database.id
  network_security_group_id = azurerm_network_security_group.database.id
}
