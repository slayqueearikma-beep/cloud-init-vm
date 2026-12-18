import hashlib
import pathlib

import yaml
from fastapi.testclient import TestClient

from tests.conftest import load_app


def test_hardened_compose_removes_vulnerable_apps_and_binds_safely(repo_root: pathlib.Path) -> None:
    compose = yaml.safe_load((repo_root / "application/docker-compose.hardened.yml").read_text(encoding="utf-8"))
    services = compose["services"]
    assert "juice-shop" not in services
    assert "dvwa" not in services
    assert set(services.keys()) == {"nginx", "fastapi", "auth"}

    assert services["fastapi"]["read_only"] is True
    assert "ALL" in services["fastapi"]["cap_drop"]
    assert services["fastapi"]["environment"]["POSTGRES_SSLMODE"] == "require"
    assert any("BACKEND_PRIVATE_IP" in p for p in services["fastapi"]["ports"])
    assert "ports" not in services["auth"]


def test_hardened_nginx_security_headers(repo_root: pathlib.Path) -> None:
    nginx_conf = (repo_root / "application/frontend/nginx.hardened.conf").read_text(encoding="utf-8")
    assert "server_tokens off;" in nginx_conf
    assert "X-Content-Type-Options" in nginx_conf
    assert "X-Frame-Options" in nginx_conf
    assert "8443" not in nginx_conf
    assert "8444" not in nginx_conf


def test_hardened_terraform_controls(repo_root: pathlib.Path) -> None:
    net_tf = (repo_root / "networking.tf").read_text(encoding="utf-8")
    assert "DenyAllOtherInbound" in net_tf
    assert "AllowBackendPostgreSQL" in net_tf

    storage_tf = (repo_root / "storage.tf").read_text(encoding="utf-8")
    assert 'default_action = "Deny"' in storage_tf
    assert "shared_access_key_enabled       = local.is_weak" in storage_tf

    id_tf = (repo_root / "identity.tf").read_text(encoding="utf-8")
    assert 'role_definition_name = "Storage Blob Data Reader"' in id_tf


def test_hardened_backend_blocks_ssrf_and_requires_auth() -> None:
    backend_mod = load_app("application/backend/app/main.py", "hardened")
    client = TestClient(backend_mod.app)

    # IMDS blocked (non-HTTPS & not in allowlist)
    r_imds = client.post(
        "/fetch",
        json={"url": "http://169.254.169.254/metadata/instance?api-version=2021-02-01"},
    )
    assert r_imds.status_code in (400, 403)

    # Private IP over HTTPS blocked
    r_priv = client.post("/fetch", json={"url": "https://10.10.2.10/health"})
    assert r_priv.status_code in (400, 403)

    # /users requires Bearer token in hardened mode
    r_users = client.get("/users")
    assert r_users.status_code == 401

    # Swagger / OpenAPI disabled in hardened mode
    assert client.get("/docs").status_code == 404


def test_hardened_auth_rejects_md5_and_verifies_pbkdf2() -> None:
    auth_mod = load_app("application/auth/app/main.py", "hardened")
    assert auth_mod._verify_password("password", "5f4dcc3b5aa765d61d8327deb882cf99") is False

    salt = "labhardenedsalt2026"
    pw = "HardenedLab!Alice#2026"
    digest = hashlib.pbkdf2_hmac("sha256", pw.encode("utf-8"), salt.encode("utf-8"), 100_000).hex()
    stored = f"pbkdf2_sha256${salt}${digest}"
    assert auth_mod._verify_password(pw, stored) is True
    assert auth_mod._verify_password("wrong", stored) is False
