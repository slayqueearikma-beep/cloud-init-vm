# Remediation & Hardened Controls

Switching `vuln_profile = "hardened"` (and `enable_ssh_admin = false`) applies the following remediations across Terraform, cloud-init, Docker Compose, and the application code.

| Control | Weak Profile | Hardened Profile | Verification Command |
|---|---|---|---|
| **SSH Hardening** | `disable_password_authentication = false`, `PermitRootLogin yes` | `disable_password_authentication = true`, `PermitRootLogin no`, `enable_ssh_admin = false` | `az vm run-command invoke ... --scripts "grep -E 'PasswordAuthentication|PermitRootLogin' /etc/ssh/sshd_config"` |
| **NSG Segmentation** | Ports `8443`, `8444`, `8000`, `8001`, `2375` open to `tester_ips` | `8443`, `8444`, `2375` removed; `8000` only from `FrontendSubnet`; `8001` internal only; explicit `DenyAllOtherInbound` at priority `4000` | `az network nsg rule list -g <RG> --nsg-name pentestlab-backend-nsg -o table` |
| **Storage Firewall & Keys** | `shared_access_key_enabled = true`, `default_action = "Deny"` | `shared_access_key_enabled = false`, `default_action = "Deny"`, bare IPv4 `ip_rules` | `az storage account show -g <RG> -n <STORAGE> --query "{keys:allowSharedKeyAccess,net:networkRuleSet.defaultAction}"` |
| **Docker API Removal** | `/etc/docker/daemon.json` listens on `tcp://0.0.0.0:2375` | `daemon.json` removed; Unix socket only | `curl --max-time 3 http://<BACKEND_IP>:2375/version` (must fail) |
| **Docker Firewalling (`DOCKER-USER`)** | Allows `tester_ips` to published ports | `DOCKER-USER` drops `169.254.169.254`, restricts `8000` to `FrontendSubnet`, `fastapi` bound to `BACKEND_PRIVATE_IP`, `auth` has no host ports | `az vm run-command invoke ... --scripts "iptables -S DOCKER-USER"` |
| **Database Least Privilege** | `lab_app_user` has `CREATEROLE`, `lab_weak_admin_role`, `ALL PRIVILEGES` | `NOCREATEROLE`, `lab_weak_admin_role` dropped, password rotated, `SELECT` on `lab_users`, `SELECT/INSERT/UPDATE` on `lab_items` | `psql ... -c "\du lab_app_user"` via `run-command` |
| **PostgreSQL TLS** | `require_secure_transport = OFF`, `sslmode=disable` | `require_secure_transport = ON`, `ssl_min_protocol_version = TLSv1.2`, `sslmode=require` | `az postgres flexible-server parameter show --name require_secure_transport ...` |
| **SSRF Prevention** | `POST /fetch` allows arbitrary URLs & headers | HTTPS-only, domain allowlist (`ALLOWED_FETCH_HOSTS`), private/link-local IP block, `follow_redirects=False` | `curl -s -o /dev/null -w "%{http_code}" -X POST http://<FRONTEND_IP>/api/fetch -d '{"url":"http://169.254.169.254/..."}'` -> `400`/`403` |
| **IMDS Protection** | Containers can reach `169.254.169.254` | App blocks `169.254.0.0/16` AND `DOCKER-USER` drops `169.254.169.254` | `az vm run-command invoke ... --scripts "iptables -S DOCKER-USER \| grep 169.254.169.254"` |
| **Managed Identity Least Privilege** | RG-scoped custom role (`Reader` + `listKeys` + `runCommand`) | Weak role unassigned; only `Storage Blob Data Reader` on Storage Account | `az role assignment list --assignee <PRINCIPAL_ID> -o table` |
| **Secret Management** | Static weak passwords, MD5 hashes, `weak-dev-jwt-secret` | Random 24/32-char Terraform passwords, PBKDF2-SHA256 hashes, `/etc/pentest-lab/.env` mode `0600` | Check `/etc/pentest-lab/.env` permissions (`stat -c '%a' /etc/pentest-lab/.env` -> `600`) |
| **Logging & Monitoring** | Verbose `/health` debug & `/docs` enabled | `/docs`, `/redoc`, `/openapi.json` disabled; `/health` stripped of debug info; Azure Budget + Auto-Shutdown active | `curl -s -o /dev/null -w "%{http_code}" http://<FRONTEND_IP>/api/docs` -> `404` |
