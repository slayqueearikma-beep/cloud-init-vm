variable "location" {
  description = "Azure region where all lab resources will be deployed."
  type        = string
  default     = "swedencentral"

  validation {
    condition     = length(trimspace(var.location)) > 0
    error_message = "location must be a non-empty Azure region name."
  }
}

variable "resource_group_name" {
  description = "Name of the single Azure Resource Group containing all lab resources."
  type        = string
  default     = "rg-azure-pentest-lab"

  validation {
    condition     = can(regex("^[a-zA-Z0-9._()-]{1,90}$", var.resource_group_name))
    error_message = "resource_group_name must be 1-90 characters of alphanumerics, periods, underscores, hyphens, or parentheses."
  }
}

variable "lab_prefix" {
  description = "Short lowercase alphanumeric prefix used for resource naming."
  type        = string
  default     = "pentestlab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.lab_prefix))
    error_message = "lab_prefix must start with a lowercase letter and be 3-12 lowercase alphanumeric characters."
  }
}

variable "vnet_address_space" {
  description = "Address space for the lab Virtual Network."
  type        = list(string)
  default     = ["10.10.0.0/16"]

  validation {
    condition     = length(var.vnet_address_space) == 1 && can(cidrnetmask(var.vnet_address_space[0]))
    error_message = "vnet_address_space must contain exactly one valid IPv4 CIDR block."
  }
}

variable "frontend_subnet_cidr" {
  description = "CIDR block for FrontendSubnet."
  type        = string
  default     = "10.10.1.0/24"

  validation {
    condition     = can(cidrnetmask(var.frontend_subnet_cidr))
    error_message = "frontend_subnet_cidr must be a valid IPv4 CIDR."
  }
}

variable "backend_subnet_cidr" {
  description = "CIDR block for BackendSubnet."
  type        = string
  default     = "10.10.2.0/24"

  validation {
    condition     = can(cidrnetmask(var.backend_subnet_cidr))
    error_message = "backend_subnet_cidr must be a valid IPv4 CIDR."
  }
}

variable "database_subnet_cidr" {
  description = "CIDR block for DatabaseSubnet (delegated to PostgreSQL Flexible Server)."
  type        = string
  default     = "10.10.3.0/24"

  validation {
    condition     = can(cidrnetmask(var.database_subnet_cidr))
    error_message = "database_subnet_cidr must be a valid IPv4 CIDR."
  }
}

variable "frontend_private_ip" {
  description = "Static private IPv4 address for the Frontend VM."
  type        = string
  default     = "10.10.1.10"

  validation {
    condition     = can(regex("^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$", var.frontend_private_ip))
    error_message = "frontend_private_ip must be a valid IPv4 address."
  }
}

variable "backend_private_ip" {
  description = "Static private IPv4 address for the Backend VM."
  type        = string
  default     = "10.10.2.10"

  validation {
    condition     = can(regex("^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$", var.backend_private_ip))
    error_message = "backend_private_ip must be a valid IPv4 address."
  }
}

variable "frontend_vm_size" {
  description = "Azure VM SKU for the Frontend VM (minimum 4 GiB RAM recommended for Juice Shop + DVWA + Nginx)."
  type        = string
  default     = "Standard_B2s"
}

variable "backend_vm_size" {
  description = "Azure VM SKU for the Backend VM (minimum 4 GiB RAM recommended for FastAPI + Auth + Docker workloads)."
  type        = string
  default     = "Standard_B2s"
}

variable "admin_username" {
  description = "Administrator username for both Ubuntu 24.04 LTS VMs."
  type        = string
  default     = "labadmin"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{1,31}$", var.admin_username)) && !contains(["root", "admin", "administrator", "ubuntu"], var.admin_username)
    error_message = "admin_username must be a valid Linux username and not a reserved name (root, admin, administrator, ubuntu)."
  }
}

variable "ssh_public_key" {
  description = "SSH public key installed on both VMs for administrative access."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp256)\\s+[A-Za-z0-9+/=]+", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be a valid OpenSSH public key (ssh-ed25519, ssh-rsa, or ecdsa-sha2-nistp256)."
  }
}

variable "tester_ips" {
  description = "Exactly three authorized tester public IPv4 /32 CIDRs allowed to access permitted lab endpoints."
  type        = list(string)

  validation {
    condition = (
      length(var.tester_ips) == 2 &&
      length(distinct(var.tester_ips)) == 2 &&
      alltrue([
        for ip in var.tester_ips :
        can(regex("^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)/32$", ip))
      ])
    )
    error_message = "tester_ips must contain exactly three distinct valid IPv4 /32 CIDRs (e.g., [\"203.0.113.10/32\", \"203.0.113.11/32\", \"203.0.113.12/32\"])."
  }
}

variable "deployer_ip" {
  description = "Optional bare IPv4 address of the Terraform deployer machine for Storage Account firewall access during deployment."
  type        = string
  default     = null

  validation {
    condition     = var.deployer_ip == null || can(regex("^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$", var.deployer_ip))
    error_message = "deployer_ip must be null or a valid bare IPv4 address without CIDR suffix."
  }
}

variable "vuln_profile" {
  description = "Deployment security profile: 'weak' (intentionally vulnerable) or 'hardened' (remediated)."
  type        = string
  default     = "weak"

  validation {
    condition     = contains(["weak", "hardened"], var.vuln_profile)
    error_message = "vuln_profile must be either 'weak' or 'hardened'."
  }
}

variable "enable_ssh_admin" {
  description = "Controls whether public SSH (TCP/22) from tester_ips is permitted. In hardened profile, set false and use az vm run-command invoke."
  type        = bool
  default     = true
}

variable "app_repo_url" {
  description = "Git repository URL containing the application source, Docker Compose profiles, and static frontend bundle."
  type        = string
  default     = "https://github.com/example-org/azure-pentest-lab-app.git"

  validation {
    condition     = can(regex("^https://", var.app_repo_url))
    error_message = "app_repo_url must be an HTTPS Git repository URL."
  }
}

variable "app_repo_ref" {
  description = "Immutable Git tag or full commit SHA to checkout during cloud-init provisioning."
  type        = string
  default     = "v1.0.0"

  validation {
    condition     = length(trimspace(var.app_repo_ref)) > 0 && !contains(["main", "master", "HEAD"], var.app_repo_ref)
    error_message = "app_repo_ref must be pinned to an immutable tag or commit SHA (not main, master, or HEAD)."
  }
}

variable "juice_shop_port" {
  description = "Dedicated public/Nginx port for OWASP Juice Shop in weak profile."
  type        = number
  default     = 8443

  validation {
    condition     = var.juice_shop_port >= 1024 && var.juice_shop_port <= 65535 && floor(var.juice_shop_port) == var.juice_shop_port
    error_message = "juice_shop_port must be an integer between 1024 and 65535."
  }
}

variable "dvwa_port" {
  description = "Dedicated public/Nginx port for DVWA in weak profile."
  type        = number
  default     = 8444

  validation {
    condition     = var.dvwa_port >= 1024 && var.dvwa_port <= 65535 && floor(var.dvwa_port) == var.dvwa_port
    error_message = "dvwa_port must be an integer between 1024 and 65535."
  }
}

variable "fastapi_port" {
  description = "Port for the Backend FastAPI application."
  type        = number
  default     = 8000

  validation {
    condition     = var.fastapi_port >= 1024 && var.fastapi_port <= 65535 && floor(var.fastapi_port) == var.fastapi_port
    error_message = "fastapi_port must be an integer between 1024 and 65535."
  }
}

variable "auth_service_port" {
  description = "Port for the Backend Authentication service."
  type        = number
  default     = 8001

  validation {
    condition     = var.auth_service_port >= 1024 && var.auth_service_port <= 65535 && floor(var.auth_service_port) == var.auth_service_port
    error_message = "auth_service_port must be an integer between 1024 and 65535."
  }
}

variable "budget_amount" {
  description = "Monthly Azure cost budget threshold in USD (alerts only; does not stop resources)."
  type        = number
  default     = 50

  validation {
    condition     = var.budget_amount > 0
    error_message = "budget_amount must be greater than 0."
  }
}

variable "budget_start_date" {
  description = "Optional RFC3339 monthly start date for the Azure budget (YYYY-MM-01T00:00:00Z). Defaults to first day of current month via time_static."
  type        = string
  default     = null

  validation {
    condition     = var.budget_start_date == null || can(regex("^\\d{4}-(0[1-9]|1[0-2])-01T00:00:00Z$", var.budget_start_date))
    error_message = "budget_start_date must match ^\\d{4}-(0[1-9]|1[0-2])-01T00:00:00Z$ (e.g. 2026-12-01T00:00:00Z)."
  }
}

variable "budget_contact_emails" {
  description = "List of email addresses to notify when budget thresholds are reached."
  type        = list(string)
  default     = ["security-lab@example.com"]

  validation {
    condition     = length(var.budget_contact_emails) > 0 && alltrue([for e in var.budget_contact_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "budget_contact_emails must contain at least one valid email address."
  }
}

variable "auto_shutdown_time" {
  description = "Daily VM auto-shutdown time in 24-hour HHMM format."
  type        = string
  default     = "2200"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3])[0-5][0-9]$", var.auto_shutdown_time))
    error_message = "auto_shutdown_time must be in 24-hour HHMM format (e.g., 2200)."
  }
}

variable "timezone" {
  description = "Timezone for the VM auto-shutdown schedule (Azure DevTest timezone ID)."
  type        = string
  default     = "UTC"
}

variable "tags" {
  description = "Additional tags applied to all taggable resources."
  type        = map(string)
  default     = {}
}

check "port_uniqueness" {
  assert {
    condition = (
      length(distinct([
        var.juice_shop_port,
        var.dvwa_port,
        var.fastapi_port,
        var.auth_service_port,
        22,
        80,
        443,
        2375,
        5432,
        8080
      ])) == 10
    )
    error_message = "Configured application ports (juice_shop_port, dvwa_port, fastapi_port, auth_service_port) must be distinct and must not conflict with reserved ports (22, 80, 443, 2375, 5432, 8080)."
  }
}
