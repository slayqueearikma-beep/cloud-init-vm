#!/usr/bin/env bash
set -euo pipefail

FRONTEND_IP="${1:?Usage: $0 <frontend_public_ip> <backend_public_ip>}"
BACKEND_IP="${2:?Usage: $0 <frontend_public_ip> <backend_public_ip>}"

echo "[test-weak] 1. Checking static frontend..."
curl -fsS "http://${FRONTEND_IP}/" | grep -q "Azure Multi-Tier Cybersecurity Pentest Lab"

echo "[test-weak] 2. Checking backend health via Nginx proxy..."
curl -fsS "http://${FRONTEND_IP}/api/health" | grep -q '"profile":"weak"'

echo "[test-weak] 3. Checking Juice Shop (8443) and DVWA (8444)..."
curl -fsS -o /dev/null -w "%{http_code}\n" "http://${FRONTEND_IP}:8443" | grep -qE "^(200|302)$"
curl -fsS -o /dev/null -w "%{http_code}\n" "http://${FRONTEND_IP}:8444" | grep -qE "^(200|302)$"

echo "[test-weak] 4. Checking SSRF-to-IMDS path..."
IMDS_RESP=$(curl -fsS -X POST "http://${FRONTEND_IP}/api/fetch" \
  -H "Content-Type: application/json" \
  -d '{"url":"http://169.254.169.254/metadata/instance?api-version=2021-02-01","headers":{"Metadata":"true"}}')
echo "${IMDS_RESP}" | grep -q '"status_code":200'

echo "[test-weak] 5. Checking Docker TCP API (2375) from authorized tester IP..."
curl -fsS "http://${BACKEND_IP}:2375/version" | grep -q "ApiVersion"

echo "[test-weak] Weak-profile verification complete."
