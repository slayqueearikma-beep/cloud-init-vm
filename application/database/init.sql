-- Reference schema for Azure Pentest Lab
-- Actual role creation, privilege hardening, and idempotent seeding are executed
-- by /opt/pentest-lab/scripts/database-init.sh via systemd (pentest-db-init.service).

CREATE TABLE IF NOT EXISTS lab_users (
    id SERIAL PRIMARY KEY,
    username VARCHAR(64) UNIQUE NOT NULL,
    email VARCHAR(128) NOT NULL,
    password_hash VARCHAR(256) NOT NULL,
    role VARCHAR(32) NOT NULL DEFAULT 'user',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS lab_items (
    id SERIAL PRIMARY KEY,
    name VARCHAR(128) UNIQUE NOT NULL,
    category VARCHAR(64) NOT NULL,
    classification VARCHAR(32) NOT NULL DEFAULT 'internal',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
