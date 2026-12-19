#!/bin/sh
set -eu

# ==============================================================================
# OpsTrack Zero-Touch CD Pre-Flight Quality Gate
# Validates application structure, deployment scripts, and telemetry elements
# ==============================================================================

echo "=================================================="
echo " Starting OpsTrack CD Pre-Flight Quality Gate     "
echo "=================================================="

EXIT_CODE=0

# Resolve application root directory
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

# 1. Verify existence of required core application & deployment files
REQUIRED_FILES="index.html Dockerfile entrypoint.sh scripts/deploy.sh iac/main.tf"
for file in $REQUIRED_FILES; do
  if [ -f "$file" ]; then
    echo "[PASS] Found required file: $file"
  else
    echo "[FAIL] Missing required file: $file" >&2
    EXIT_CODE=1
  fi
done

# 2. Check for required telemetry DOM IDs in index.html
REQUIRED_IDS="telemetry-env telemetry-sha telemetry-deployer telemetry-time telemetry-guard"
for id in $REQUIRED_IDS; do
  if grep -q "id=\"$id\"" index.html 2>/dev/null; then
    echo "[PASS] Verified telemetry element: id=\"$id\""
  else
    echo "[FAIL] Missing telemetry element in index.html: id=\"$id\"" >&2
    EXIT_CODE=1
  fi
done

# 3. Verify deploy.sh contains rollback guard logic
if grep -q "PREVIOUS_IMAGE" scripts/deploy.sh 2>/dev/null && grep -q "health" scripts/deploy.sh 2>/dev/null; then
  echo "[PASS] scripts/deploy.sh contains self-healing rollback guard"
else
  echo "[FAIL] scripts/deploy.sh missing rollback or health check logic" >&2
  EXIT_CODE=1
fi

# 4. Check for IMDSv2 enforcement in Terraform configuration
if grep -q "http_tokens.*required" iac/main.tf 2>/dev/null; then
  echo "[PASS] iac/main.tf enforces IMDSv2 tokens"
else
  echo "[FAIL] iac/main.tf does not enforce IMDSv2 tokens" >&2
  EXIT_CODE=1
fi

echo "=================================================="
if [ $EXIT_CODE -eq 0 ]; then
  echo " [SUCCESS] All OpsTrack CD pre-flight checks passed! "
  echo "=================================================="
  exit 0
else
  echo " [FAILURE] OpsTrack CD pre-flight checks failed!     "
  echo "=================================================="
  exit 1
fi
