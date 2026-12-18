import pathlib
import re

import yaml
from fastapi.testclient import TestClient

from tests.conftest import load_app


def test_weak_compose_services_and_ports(repo_root: pathlib.Path) -> None:
    compose = yaml.safe_load((repo_root / "application/docker-compose.weak.yml").read_text(encoding="utf-8"))
    services = compose["services"]
    assert {"nginx", "juice-shop", "dvwa", "fastapi", "auth"}.issubset(services.keys())
    nginx_ports = services["nginx"]["ports"]
    assert any("8443" in p for p in nginx_ports)
    assert any("8444" in p for p in nginx_ports)
    assert services["fastapi"]["environment"]["VULN_PROFILE"] == "weak"
    assert services["fastapi"]["environment"]["POSTGRES_SSLMODE"] == "disable"


def test_weak_nginx_dedicated_ports(repo_root: pathlib.Path) -> None:
    nginx_conf = (repo_root / "application/frontend/nginx.weak.conf").read_text(encoding="utf-8")
    assert "listen ${JUICE_SHOP_PORT};" in nginx_conf
    assert "listen ${DVWA_PORT};" in nginx_conf
    assert "/juice/" not in nginx_conf
    assert "/dvwa/" not in nginx_conf


def test_weak_terraform_controls(repo_root: pathlib.Path) -> None:
    db_tf = (repo_root / "database.tf").read_text(encoding="utf-8")
    assert 'value     = local.is_weak ? "OFF" : "ON"' in db_tf
    assert 'public_network_access_enabled = false' in db_tf

    id_tf = (repo_root / "identity.tf").read_text(encoding="utf-8")
    assert "Microsoft.Storage/storageAccounts/listKeys/action" in id_tf
    assert "Microsoft.Compute/virtualMachines/runCommand/action" in id_tf
    assert 'role_definition_name = "Contributor"' not in id_tf


def test_weak_backend_ssrf_and_debug_behavior(monkeypatch) -> None:
    backend_mod = load_app("application/backend/app/main.py", "weak")

    class FakeResp:
        status_code = 200
        headers = {"Content-Type": "application/json"}
        text = '{"compute":{"name":"pentestlab-backend"}}'

    class FakeAsyncClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return False

        async def get(self, url, headers=None):
            assert url.startswith("http://169.254.169.254")
            assert headers == {"Metadata": "true"}
            return FakeResp()

    monkeypatch.setattr(backend_mod.httpx, "AsyncClient", FakeAsyncClient)
    client = TestClient(backend_mod.app)

    resp = client.post(
        "/fetch",
        json={
            "url": "http://169.254.169.254/metadata/instance?api-version=2021-02-01",
            "headers": {"Metadata": "true"},
        },
    )
    assert resp.status_code == 200
    assert "pentestlab-backend" in resp.json()["body"]


def test_weak_auth_md5_and_jwt() -> None:
    auth_mod = load_app("application/auth/app/main.py", "weak")
    # MD5("password") == 5f4dcc3b5aa765d61d8327deb882cf99
    assert auth_mod._verify_password("password", "5f4dcc3b5aa765d61d8327deb882cf99") is True
    assert auth_mod._verify_password("wrong", "5f4dcc3b5aa765d61d8327deb882cf99") is False


def test_cloudinit_template_escaping(repo_root: pathlib.Path) -> None:
    allowed = {
        "vuln_profile", "admin_username", "app_repo_url", "app_repo_ref",
        "juice_shop_port", "dvwa_port", "fastapi_port", "auth_service_port",
        "docker_tcp_port", "frontend_subnet_cidr", "frontend_private_ip",
        "backend_private_ip", "tester_ips_csv", "postgres_fqdn", "postgres_db_name",
        "postgres_admin", "postgres_admin_pw", "postgres_app_pw",
        "storage_account_name", "storage_container", "azure_client_id",
        "jwt_secret", "db_init_script_b64",
    }
    for path in (repo_root / "cloud-init").glob("*.tftpl"):
        text = path.read_text(encoding="utf-8")
        for m in re.finditer(r"(?<!\$)\$\{([A-Za-z0-9_]+)\}", text):
            assert m.group(1) in allowed, f"Unescaped shell var {m.group(0)} in {path}"
        assert not re.search(r"(?<!%)%\{", text), f"Unescaped %{{ in {path}"
