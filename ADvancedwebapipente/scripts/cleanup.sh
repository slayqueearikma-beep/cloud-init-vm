#!/usr/bin/env bash
set -euo pipefail

echo "[cleanup] Destroying all Azure Pentest Lab resources..."
terraform destroy -auto-approve

echo "[cleanup] Verifying state is empty..."
if [ -n "$(terraform state list)" ]; then
  echo "WARNING: Remaining resources in Terraform state:"
  terraform state list
  exit 1
fi
echo "[cleanup] All lab resources destroyed cleanly."
