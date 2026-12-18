#!/usr/bin/env bash
set -euo pipefail

FRONTEND_IP="${1:?Usage: $0 <frontend_public_ip> <resource_group> <frontend_vm> <backend_vm>}"
RG="${2:?Usage: $0 <frontend_public_ip> <resource_group> <frontend_vm> <backend_vm>}"
FRONTEND_VM="${3:?Usage: $0 <frontend_public_ip> <resource_group> <frontend_vm> <backend_vm>}"
BACKEND_VM="${4:?Usage: $0 <frontend_public_ip> <resource_group> <frontend_vm> <backend_vm>}"

echo "[test-hardened] 1. Checking static frontend..."
curl -fsS "http://${FRONTEND_IP}/" | grep -q "Azure Multi-Tier Cybersecurity Pentest Lab"

echo "[test-hardened] 2. Checking backend health via Nginx proxy..."
curl -fsS "http://${FRONTEND_IP}/api/health" | grep -q '"profile":"hardened"'

echo "[test-hardened] 3. Confirming Juice Shop (8443) and DVWA (8444) are unreachable..."
if curl -fsS --max-time 3 "http://${FRONTEND_IP}:8443" >/dev/null 2>&1; then
  echo "ERROR: Port 8443 should be closed in hardened profile!" >&2
  exit 1
fi
if curl -fsS --max-time 3 "http://${FRONTEND_IP}:8444" >/dev/null 2>&1; then
  echo "ERROR: Port 8444 should be closed in hardened profile!" >&2
  exit 1
fi

echo "[test-hardened] 4. Confirming SSRF-to-IMDS is blocked (HTTP 400/403)..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST "http://${FRONTEND_IP}/api/fetch" \
  -H "Content-Type: application/json" \
  -d '{"url":"http://169.254.169.254/metadata/instance?api-version=2021-02-01","headers":{"Metadata":"true"}}')
if [ "${HTTP_CODE}" != "400" ] && [ "${HTTP_CODE}" != "403" ]; then
  echo "ERROR: Expected 400/403 for SSRF IMDS attempt, got ${HTTP_CODE}" >&2
  exit 1
fi

echo "[test-hardened] 5. Validating VMs without SSH via az vm run-command invoke..."
az vm run-command invoke -g "${RG}" -n "${FRONTEND_VM}" --command-id RunShellScript \
  --scripts "ufw status verbose && iptables -S DOCKER-USER && docker ps --format '{{.Names}} {{.Ports}}'"

az vm run-command invoke -g "${RG}" -n "${BACKEND_VM}" --command-id RunShellScript \
  --scripts "ufw status verbose && iptables -S DOCKER-USER && systemctl status pentest-db-init.service --no-pager && docker ps --format '{{.Names}} {{.Ports}}'"

echo "[test-hardened] Hardened-profile verification complete."
