# Phase 1 Interface Contract

This document defines the immutable interface contract established at the end of Phase 1. Phases 2–4 reuse these names, ports, IPs, paths, environment variables, Compose service names, template variables, and Terraform outputs verbatim.

## 1. Profile Names

- `weak`
- `hardened`

## 2. Ports

| Service / Protocol | Port | Variable / Constant | Weak Profile Exposure | Hardened Profile Exposure |
|---|---:|---|---|---|
| HTTP (Nginx static frontend & `/api` proxy) | `80` | Fixed | `tester_ips` | `tester_ips` |
| HTTPS (Nginx TLS) | `443` | Fixed | `tester_ips` | `tester_ips` |
| SSH | `22` | `enable_ssh_admin` | `tester_ips` (if `enable_ssh_admin = true`) | `tester_ips` only if `enable_ssh_admin = true` (default `false`) |
| OWASP Juice Shop | `8443` | `var.juice_shop_port` | `tester_ips` | Removed |
| DVWA | `8444` | `var.dvwa_port` | `tester_ips` | Removed |
| Backend FastAPI | `8000` | `var.fastapi_port` | `FrontendSubnet` + `tester_ips` | `FrontendSubnet` only |
| Backend Auth Service | `8001` | `var.auth_service_port` | `FrontendSubnet` + `tester_ips` | `FrontendSubnet` / internal Docker network only |
| Docker TCP API | `2375` | `local.docker_tcp_port` | `tester_ips` | Disabled |
| PostgreSQL Flexible Server | `5432` | Fixed | `BackendSubnet` only | `BackendSubnet` only |

## 3. Static Private IPs & Subnets

| Resource | Subnet Name | Subnet CIDR | Static Private IP |
|---|---|---|---|
| VNet | — | `10.10.0.0/16` (`var.vnet_address_space`) | — |
| Frontend VM | `FrontendSubnet` | `10.10.1.0/24` (`var.frontend_subnet_cidr`) | `10.10.1.10` (`var.frontend_private_ip`) |
| Backend VM | `BackendSubnet` | `10.10.2.0/24` (`var.backend_subnet_cidr`) | `10.10.2.10` (`var.backend_private_ip`) |
| PostgreSQL Flexible Server | `DatabaseSubnet` | `10.10.3.0/24` (`var.database_subnet_cidr`) | Azure-managed private IP |

## 4. Hostnames

| Component | Hostname / FQDN |
|---|---|
| Frontend VM | `${var.lab_prefix}-frontend` (default `pentestlab-frontend`) |
| Backend VM | `${var.lab_prefix}-backend` (default `pentestlab-backend`) |
| PostgreSQL Flexible Server | `${var.lab_prefix}-pg-${random_string.suffix.result}.postgres.database.azure.com` |
| Private DNS Zone | `privatelink.postgres.database.azure.com` |
| PostgreSQL Database | `pentestapp` |
| PostgreSQL Admin User | `pgadmin` |

## 5. File Paths

| Purpose | Repository / VM Path |
|---|---|
| Frontend cloud-init template | `cloud-init/frontend.yaml.tftpl` |
| Backend cloud-init template | `cloud-init/backend.yaml.tftpl` |
| Database init script template | `cloud-init/database-init.sh.tftpl` |
| VM application checkout dir | `/opt/pentest-lab` |
| VM environment file | `/etc/pentest-lab/.env` |
| VM database init script | `/opt/pentest-lab/scripts/database-init.sh` |
| VM database init systemd unit | `/etc/systemd/system/pentest-db-init.service` |
| Weak Compose file | `application/docker-compose.weak.yml` |
| Hardened Compose file | `application/docker-compose.hardened.yml` |
| Static frontend files | `application/frontend/index.html`, `application/frontend/app.js`, `application/frontend/styles.css` |
| Nginx configs | `application/frontend/nginx.weak.conf`, `application/frontend/nginx.hardened.conf` |
| FastAPI backend | `application/backend/` (`Dockerfile`, `requirements.txt`, `app/main.py`) |
| Auth service | `application/auth/` (`Dockerfile`, `requirements.txt`, `app/main.py`) |
| Database SQL helpers | `application/database/init.sql` |
| Validation & test scripts | `scripts/validate.sh`, `scripts/test-weak.sh`, `scripts/test-hardened.sh`, `scripts/cleanup.sh` |

## 6. Compose Services

- Frontend VM (`docker-compose.weak.yml` / `docker-compose.hardened.yml` with `--profile frontend-*` or dedicated compose files):
  - `nginx`
  - `juice-shop` (`weak` profile only)
  - `dvwa` (`weak` profile only)
- Backend VM:
  - `fastapi`
  - `auth`

## 7. Container Environment Variables

| Variable | Consumed By | Description |
|---|---|---|
| `VULN_PROFILE` | `fastapi`, `auth`, `nginx` | `weak` or `hardened` |
| `FASTAPI_PORT` | `fastapi`, `nginx` | Default `8000` |
| `AUTH_SERVICE_PORT` | `auth`, `fastapi`, `nginx` | Default `8001` |
| `AUTH_SERVICE_URL` | `fastapi` | `http://auth:8001` (internal Docker network) |
| `JUICE_SHOP_PORT` | `nginx`, `juice-shop` | Default `8443` (`weak` only) |
| `DVWA_PORT` | `nginx`, `dvwa` | Default `8444` (`weak` only) |
| `BACKEND_PRIVATE_IP` | `nginx` | Default `10.10.2.10` |
| `POSTGRES_HOST` | `fastapi`, `auth`, `database-init` | PostgreSQL FQDN |
| `POSTGRES_PORT` | `fastapi`, `auth`, `database-init` | `5432` |
| `POSTGRES_DB` | `fastapi`, `auth`, `database-init` | `pentestapp` |
| `POSTGRES_USER` | `fastapi`, `auth` | `lab_app_user` |
| `POSTGRES_PASSWORD` | `fastapi`, `auth` | Weak default in `weak`, rotated random in `hardened` |
| `POSTGRES_SSLMODE` | `fastapi`, `auth` | `disable` in `weak`, `require` in `hardened` |
| `JWT_SECRET` | `auth`, `fastapi` | Weak static in `weak`, random 32-char in `hardened` |
| `STORAGE_ACCOUNT_NAME` | `fastapi` | Storage account name |
| `STORAGE_CONTAINER` | `fastapi` | `lab-secrets` |
| `AZURE_CLIENT_ID` | `fastapi` | Backend User-Assigned Managed Identity client ID |

## 8. Template Variables (`templatefile()`)

- `cloud-init/frontend.yaml.tftpl`:
  `vuln_profile`, `admin_username`, `app_repo_url`, `app_repo_ref`, `juice_shop_port`, `dvwa_port`, `fastapi_port`, `auth_service_port`, `backend_private_ip`, `frontend_private_ip`, `tester_ips_csv`
- `cloud-init/backend.yaml.tftpl`:
  `vuln_profile`, `admin_username`, `app_repo_url`, `app_repo_ref`, `fastapi_port`, `auth_service_port`, `docker_tcp_port`, `frontend_subnet_cidr`, `frontend_private_ip`, `backend_private_ip`, `tester_ips_csv`, `postgres_fqdn`, `postgres_db_name`, `postgres_admin`, `postgres_admin_pw`, `postgres_app_pw`, `storage_account_name`, `storage_container`, `azure_client_id`, `jwt_secret`, `db_init_script_b64`
- `cloud-init/database-init.sh.tftpl`:
  `vuln_profile`, `postgres_fqdn`, `postgres_db_name`, `postgres_admin`, `postgres_admin_pw`, `postgres_app_pw`

## 9. Terraform Outputs

- `resource_group_name`
- `vuln_profile`
- `frontend_public_ip`
- `frontend_private_ip`
- `backend_public_ip`
- `backend_private_ip`
- `frontend_url`
- `juice_shop_url`
- `dvwa_url`
- `fastapi_url`
- `docker_tcp_endpoint`
- `postgres_fqdn`
- `postgres_database_name`
- `storage_account_name`
- `backend_identity_client_id`
- `backend_identity_principal_id`
- `weak_ssh_password` (sensitive)
- `postgres_admin_password` (sensitive)
- `budget_start_date`
