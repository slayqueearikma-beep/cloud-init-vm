locals {
  is_weak     = var.vuln_profile == "weak"
  is_hardened = var.vuln_profile == "hardened"

  frontend_hostname = "${var.lab_prefix}-frontend"
  backend_hostname  = "${var.lab_prefix}-backend"
  postgres_name     = "${var.lab_prefix}-pg-${random_string.suffix.result}"
  postgres_fqdn     = "${local.postgres_name}.postgres.database.azure.com"
  postgres_db_name  = "pentestapp"
  postgres_admin    = "pgadmin"

  storage_account_name = "${var.lab_prefix}st${random_string.suffix.result}"
  storage_container    = "lab-secrets"

  # Bare IPv4 addresses (no /32) for Storage Account network_rules.ip_rules
  tester_bare_ips = [for cidr in var.tester_ips : trimsuffix(cidr, "/32")]
  storage_allowed_ips = distinct(compact(concat(
    local.tester_bare_ips,
    var.deployer_ip != null ? [var.deployer_ip] : []
  )))

  # Docker TCP API port (only exposed in weak profile to tester_ips)
  docker_tcp_port = 2375

  # Effective SSH enablement: weak profile can enable, hardened respects enable_ssh_admin
  ssh_enabled = var.enable_ssh_admin

  # Stable RFC3339 monthly start date for Azure budget
  budget_start_date = coalesce(
    var.budget_start_date,
    format("%04d-%02d-01T00:00:00Z", time_static.budget_start.year, time_static.budget_start.month)
  )

  common_tags = merge(
    {
      Project     = "azure-pentest-lab"
      Profile     = var.vuln_profile
      ManagedBy   = "terraform"
      Environment = "lab"
    },
    var.tags
  )
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}
