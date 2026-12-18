output "resource_group_name" {
  description = "Name of the deployed Azure Resource Group."
  value       = azurerm_resource_group.main.name
}

output "vuln_profile" {
  description = "Active deployment security profile (weak or hardened)."
  value       = var.vuln_profile
}

output "frontend_public_ip" {
  description = "Public IPv4 address of the Frontend VM."
  value       = azurerm_public_ip.frontend.ip_address
}

output "frontend_private_ip" {
  description = "Static private IPv4 address of the Frontend VM."
  value       = azurerm_network_interface.frontend.private_ip_address
}

output "backend_public_ip" {
  description = "Public IPv4 address of the Backend VM (null when disabled in hardened profile without SSH)."
  value       = length(azurerm_public_ip.backend) > 0 ? azurerm_public_ip.backend[0].ip_address : null
}

output "backend_private_ip" {
  description = "Static private IPv4 address of the Backend VM."
  value       = azurerm_network_interface.backend.private_ip_address
}

output "frontend_url" {
  description = "Primary HTTP URL for the static frontend served by Nginx."
  value       = "http://${azurerm_public_ip.frontend.ip_address}"
}

output "juice_shop_url" {
  description = "OWASP Juice Shop URL (weak profile only; null in hardened profile)."
  value       = local.is_weak ? "http://${azurerm_public_ip.frontend.ip_address}:${var.juice_shop_port}" : null
}

output "dvwa_url" {
  description = "DVWA URL (weak profile only; null in hardened profile)."
  value       = local.is_weak ? "http://${azurerm_public_ip.frontend.ip_address}:${var.dvwa_port}" : null
}

output "fastapi_url" {
  description = "Backend FastAPI URL (tester-accessible in weak profile; internal via Frontend Nginx in hardened profile)."
  value       = local.is_weak && length(azurerm_public_ip.backend) > 0 ? "http://${azurerm_public_ip.backend[0].ip_address}:${var.fastapi_port}" : "http://${azurerm_public_ip.frontend.ip_address}/api"
}

output "docker_tcp_endpoint" {
  description = "Exposed Docker TCP API endpoint (weak profile only; null in hardened profile)."
  value       = local.is_weak && length(azurerm_public_ip.backend) > 0 ? "tcp://${azurerm_public_ip.backend[0].ip_address}:${local.docker_tcp_port}" : null
}

output "postgres_fqdn" {
  description = "Private FQDN of the Azure Database for PostgreSQL Flexible Server."
  value       = azurerm_postgresql_flexible_server.main.fqdn
}

output "postgres_database_name" {
  description = "Name of the application PostgreSQL database."
  value       = azurerm_postgresql_flexible_server_database.app.name
}

output "storage_account_name" {
  description = "Name of the restricted Azure Storage Account."
  value       = azurerm_storage_account.lab.name
}

output "backend_identity_client_id" {
  description = "Client ID of the Backend VM User-Assigned Managed Identity."
  value       = azurerm_user_assigned_identity.backend.client_id
}

output "backend_identity_principal_id" {
  description = "Principal ID of the Backend VM User-Assigned Managed Identity."
  value       = azurerm_user_assigned_identity.backend.principal_id
}

output "weak_ssh_password" {
  description = "Generated SSH password for weak profile testing (null in hardened profile)."
  value       = local.is_weak ? random_password.weak_ssh_password.result : null
  sensitive   = true
}

output "postgres_admin_password" {
  description = "Generated PostgreSQL administrator password."
  value       = random_password.pg_admin.result
  sensitive   = true
}

output "budget_start_date" {
  description = "Configured RFC3339 start date for the Azure consumption budget."
  value       = local.budget_start_date
}
