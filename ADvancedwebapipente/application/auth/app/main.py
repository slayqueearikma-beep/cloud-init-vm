import hashlib
import hmac
import os
from datetime import datetime, timedelta, timezone
from typing import Any

import jwt
import psycopg
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

VULN_PROFILE = os.getenv("VULN_PROFILE", "weak").lower()
POSTGRES_HOST = os.getenv("POSTGRES_HOST", "localhost")
POSTGRES_PORT = int(os.getenv("POSTGRES_PORT", "5432"))
POSTGRES_DB = os.getenv("POSTGRES_DB", "pentestapp")
POSTGRES_USER = os.getenv("POSTGRES_USER", "lab_app_user")
POSTGRES_PASSWORD = os.getenv("POSTGRES_PASSWORD", "")
POSTGRES_SSLMODE = os.getenv("POSTGRES_SSLMODE", "disable" if VULN_PROFILE == "weak" else "require")
JWT_SECRET = os.getenv("JWT_SECRET", "weak-dev-jwt-secret")

app = FastAPI(
    title="Azure Pentest Lab Auth Service",
    docs_url="/docs" if VULN_PROFILE == "weak" else None,
    redoc_url=None,
    openapi_url="/openapi.json" if VULN_PROFILE == "weak" else None,
)


class LoginRequest(BaseModel):
    username: str
    password: str


class VerifyRequest(BaseModel):
    token: str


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


def _verify_password(plain: str, stored_hash: str) -> bool:
    if stored_hash.startswith("pbkdf2_sha256$"):
        _, salt, expected_hex = stored_hash.split("$", 2)
        derived = hashlib.pbkdf2_hmac("sha256", plain.encode("utf-8"), salt.encode("utf-8"), 100_000).hex()
        return hmac.compare_digest(derived, expected_hex)
    if VULN_PROFILE == "weak":
        md5_hex = hashlib.md5(plain.encode("utf-8")).hexdigest()
        return hmac.compare_digest(md5_hex, stored_hash) or hmac.compare_digest(plain, stored_hash)
    return False


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok", "service": "auth", "profile": VULN_PROFILE}


@app.post("/login")
def login(req: LoginRequest) -> dict[str, Any]:
    with get_db_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id, username, password_hash, role FROM lab_users WHERE username = %s;",
                (req.username,),
            )
            row = cur.fetchone()

    if not row or not _verify_password(req.password, row[2]):
        raise HTTPException(status_code=401, detail="Invalid username or password.")

    ttl = timedelta(days=7) if VULN_PROFILE == "weak" else timedelta(minutes=15)
    now = datetime.now(timezone.utc)
    payload = {
        "sub": row[1],
        "uid": row[0],
        "role": row[3],
        "iat": int(now.timestamp()),
        "exp": int((now + ttl).timestamp()),
    }
    token = jwt.encode(payload, JWT_SECRET, algorithm="HS256")
    return {
        "access_token": token,
        "token_type": "bearer",
        "role": row[3],
        "profile": VULN_PROFILE,
    }


@app.post("/verify")
def verify(req: VerifyRequest) -> dict[str, Any]:
    try:
        decoded = jwt.decode(req.token, JWT_SECRET, algorithms=["HS256"])
        return {"valid": True, "claims": decoded}
    except jwt.PyJWTError as exc:
        raise HTTPException(status_code=401, detail=f"Token invalid: {exc}") from exc
