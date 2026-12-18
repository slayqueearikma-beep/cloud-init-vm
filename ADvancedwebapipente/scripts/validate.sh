#!/usr/bin/env bash
set -euo pipefail

echo "[validate] Checking Terraform formatting..."
terraform fmt -check -recursive

echo "[validate] Initializing Terraform (backend=false)..."
terraform init -backend=false -input=false >/dev/null

echo "[validate] Running terraform validate..."
terraform validate

echo "[validate] Checking .tftpl templates for unescaped shell variables..."
python3 - <<'PY'
import pathlib, re, sys

allowed = {
    "vuln_profile", "admin_username", "app_repo_url", "app_repo_ref",
    "juice_shop_port", "dvwa_port", "fastapi_port", "auth_service_port",
    "docker_tcp_port", "frontend_subnet_cidr", "frontend_private_ip",
    "backend_private_ip", "tester_ips_csv", "postgres_fqdn", "postgres_db_name",
    "postgres_admin", "postgres_admin_pw", "postgres_app_pw",
    "storage_account_name", "storage_container", "azure_client_id",
    "jwt_secret", "db_init_script_b64",
}

errors = []
for path in pathlib.Path("cloud-init").glob("*.tftpl"):
    text = path.read_text(encoding="utf-8")
    # Find ${VAR} not preceded by $ (i.e. not $${VAR})
    for m in re.finditer(r"(?<!\$)\$\{([A-Za-z0-9_]+)\}", text):
        var = m.group(1)
        if var not in allowed:
            errors.append(f"{path}: unescaped shell variable ${{{var}}}")
    if re.search(r"(?<!%)%\{", text):
        errors.append(f"{path}: unescaped literal '%{{' found (must be '%%{{')")

if errors:
    for e in errors:
        print("ERROR:", e, file=sys.stderr)
    sys.exit(1)
print("[validate] Template escaping check passed.")
PY

echo "[validate] Validating Docker Compose configurations..."
docker compose -f application/docker-compose.weak.yml --profile frontend --profile backend config --quiet
docker compose -f application/docker-compose.hardened.yml --profile frontend --profile backend config --quiet

echo "[validate] Running pytest suites..."
pytest -q tests/

echo "[validate] All static & behavioral checks passed."
