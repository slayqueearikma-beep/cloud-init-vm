# PostgreSQL runs as a Docker container on the Backend VM (see application/docker-compose.*.yml)
# to avoid Azure PostgreSQL Flexible Server regional capacity restrictions.

resource "random_password" "pg_admin" {
  length           = 24
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "random_password" "pg_app_hardened" {
  length           = 24
  special          = true
  override_special = "!#$%&*()-_=+[]{}:?"
}
