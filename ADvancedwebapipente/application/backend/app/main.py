import ipaddress
import os
import socket
from typing import Any
from urllib.parse import urlparse

import httpx
import psycopg
from azure.identity import ManagedIdentityCredential
from azure.storage.blob import BlobServiceClient
from fastapi import FastAPI, Header, HTTPException, Query
from pydantic import BaseModel

VULN_PROFILE = os.getenv("VULN_PROFILE", "weak").lower()
POSTGRES_HOST = os.getenv("POSTGRES_HOST", "localhost")
POSTGRES_PORT = int(os.getenv("POSTGRES_PORT", "5432"))
POSTGRES_DB = os.getenv("POSTGRES_DB", "pentestapp")
POSTGRES_USER = os.getenv("POSTGRES_USER", "lab_app_user")
POSTGRES_PASSWORD = os.getenv("POSTGRES_PASSWORD", "")
POSTGRES_SSLMODE = os.getenv("POSTGRES_SSLMODE", "disable" if VULN_PROFILE == "weak" else "require")
AUTH_SERVICE_URL = os.getenv("AUTH_SERVICE_URL", "http://auth:8001")
STORAGE_ACCOUNT_NAME = os.getenv("STORAGE_ACCOUNT_NAME", "")
STORAGE_CONTAINER = os.getenv("STORAGE_CONTAINER", "lab-secrets")
AZURE_CLIENT_ID = os.getenv("AZURE_CLIENT_ID", "")

ALLOWED_FETCH_HOSTS = {"example.com", "www.example.com"}

app = FastAPI(
    title="Azure Pentest Lab API",
    docs_url="/docs" if VULN_PROFILE == "weak" else None,
    redoc_url="/redoc" if VULN_PROFILE == "weak" else None,
    openapi_url="/openapi.json" if VULN_PROFILE == "weak" else None,
)


def get_db_conn() -> psycopg.Connection:
    return psycopg.connect(
        host=POSTGRES_HOST,
        port=POSTGRES_PORT,
        dbname=POSTGRES_DB,
        user=POSTGRES_USER,
        password=POSTGRES_PASSWORD,
        sslmode=POSTGRES_SSLMODE,
        connect_timeout=5,
    )


class FetchRequest(BaseModel):
    url: str
    headers: dict[str, str] | None = None


class LoginProxyRequest(BaseModel):
    username: str
    password: str


def _validate_safe_url(raw_url: str) -> str:
    parsed = urlparse(raw_url)
    if parsed.scheme != "https":
        raise HTTPException(status_code=400, detail="Only HTTPS URLs are permitted.")
    hostname = parsed.hostname
    if not hostname or hostname.lower() not in ALLOWED_FETCH_HOSTS:
        raise HTTPException(status_code=403, detail="Target host is not in the allowlist.")
    try:
        infos = socket.getaddrinfo(hostname, parsed.port or 443, type=socket.SOCK_STREAM)
    except socket.gaierror as exc:
        raise HTTPException(status_code=400, detail="Unable to resolve target host.") from exc

    for info in infos:
        ip_obj = ipaddress.ip_address(info[4][0])
        if (
            ip_obj.is_private
            or ip_obj.is_loopback
            or ip_obj.is_link_local
            or ip_obj.is_reserved
            or ip_obj.is_multicast
        ):
            raise HTTPException(status_code=403, detail="Resolved IP address is blocked.")
    return raw_url


async def _verify_bearer(authorization: str | None) -> dict[str, Any]:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token.")
    token = authorization.split(" ", 1)[1].strip()
    async with httpx.AsyncClient(timeout=5.0) as client:
        resp = await client.post(f"{AUTH_SERVICE_URL}/verify", json={"token": token})
    if resp.status_code != 200:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")
    return resp.json()


@app.get("/health")
def health() -> dict[str, Any]:
    db_status = "disconnected"
    try:
        with get_db_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1;")
                cur.fetchone()
        db_status = "connected"
    except Exception as exc:
        db_status = f"error: {exc}" if VULN_PROFILE == "weak" else "error"

    payload: dict[str, Any] = {
        "status": "ok",
        "profile": VULN_PROFILE,
        "database": db_status,
    }
    if VULN_PROFILE == "weak":
        payload["debug"] = {
            "postgres_host": POSTGRES_HOST,
            "postgres_user": POSTGRES_USER,
            "storage_account": STORAGE_ACCOUNT_NAME,
            "azure_client_id": AZURE_CLIENT_ID,
        }
    return payload


@app.get("/items")
def list_items() -> list[dict[str, Any]]:
    with get_db_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT id, name, category, classification FROM lab_items ORDER BY id;")
            rows = cur.fetchall()
    return [
        {"id": r[0], "name": r[1], "category": r[2], "classification": r[3]}
        for r in rows
    ]


@app.get("/users")
async def list_users(
    q: str = Query(default=""),
    authorization: str | None = Header(default=None),
) -> list[dict[str, Any]]:
    if VULN_PROFILE == "hardened":
        await _verify_bearer(authorization)
        with get_db_conn() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT id, username, role FROM lab_users WHERE username ILIKE %s ORDER BY id;",
                    (f"%{q}%",),
                )
                rows = cur.fetchall()
        return [{"id": r[0], "username": r[1], "role": r[2]} for r in rows]

    # Intentionally vulnerable SQL query in weak profile for SQLi demonstration
    with get_db_conn() as conn:
        with conn.cursor() as cur:
            query = (
                "SELECT id, username, email, role FROM lab_users "
                f"WHERE username LIKE '%{q}%' ORDER BY id;"
            )
            cur.execute(query)
            rows = cur.fetchall()
    return [
        {"id": r[0], "username": r[1], "email": r[2], "role": r[3]}
        for r in rows
    ]


@app.post("/fetch")
async def fetch_url(req: FetchRequest) -> dict[str, Any]:
    if VULN_PROFILE == "hardened":
        safe_url = _validate_safe_url(req.url)
        async with httpx.AsyncClient(timeout=5.0, follow_redirects=False) as client:
            resp = await client.get(safe_url)
        return {
            "status_code": resp.status_code,
            "body": resp.text[:2048],
        }

    # Intentionally vulnerable SSRF endpoint in weak profile (allows IMDS & internal targets)
    async with httpx.AsyncClient(timeout=5.0, follow_redirects=True) as client:
        resp = await client.get(req.url, headers=req.headers or {})
    return {
        "status_code": resp.status_code,
        "headers": dict(resp.headers),
        "body": resp.text[:8192],
    }


@app.post("/auth/login")
async def login_proxy(req: LoginProxyRequest) -> dict[str, Any]:
    async with httpx.AsyncClient(timeout=5.0) as client:
        resp = await client.post(f"{AUTH_SERVICE_URL}/login", json=req.model_dump())
    if resp.status_code != 200:
        raise HTTPException(status_code=resp.status_code, detail=resp.json().get("detail", "Auth failed"))
    return resp.json()


@app.get("/storage/blobs")
async def list_storage_blobs(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    if VULN_PROFILE == "hardened":
        await _verify_bearer(authorization)
    if not STORAGE_ACCOUNT_NAME:
        raise HTTPException(status_code=500, detail="Storage account not configured.")
    credential = ManagedIdentityCredential(client_id=AZURE_CLIENT_ID or None)
    account_url = f"https://{STORAGE_ACCOUNT_NAME}.blob.core.windows.net"
    client = BlobServiceClient(account_url=account_url, credential=credential)
    container_client = client.get_container_client(STORAGE_CONTAINER)
    blobs = [blob.name for blob in container_client.list_blobs()]
    return {"container": STORAGE_CONTAINER, "blobs": blobs}
