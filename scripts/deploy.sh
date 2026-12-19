#!/bin/bash
set -euo pipefail

# ==============================================================================
# OpsTrack Zero-Touch Self-Healing Deployment Script
# Executed on target AWS host by GitHub Actions CD runner
# Includes automated health validation and instant rollback guard
# ==============================================================================

RELEASE_TAG="${1:-latest}"
DOCKER_USER="${2:-${DOCKERHUB_USERNAME:-opstrackdevops}}"
IMAGE_REPO="${DOCKER_USER}/opstrack"
TARGET_IMAGE="${IMAGE_REPO}:${RELEASE_TAG}"
CONTAINER_NAME="opstrack-live"

echo "=================================================="
echo " Starting OpsTrack Zero-Touch Deployment          "
echo " Target Image: ${TARGET_IMAGE}                    "
echo " Timestamp:    $(date -u +"%Y-%m-%dT%H:%M:%SZ")   "
echo "=================================================="

# 1. Record currently running container image for automated rollback
PREVIOUS_IMAGE=""
if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
  PREVIOUS_IMAGE=$(docker inspect --format='{{.Config.Image}}' "${CONTAINER_NAME}" 2>/dev/null || echo "")
  echo "[DEPLOY] Recorded current active image: ${PREVIOUS_IMAGE}"
fi

# 2. Pull the newly published container image from registry
echo "[DEPLOY] Pulling target release from Docker Hub: ${TARGET_IMAGE}..."
docker pull "${TARGET_IMAGE}"

# 3. Stop and remove the existing container
if [ -n "${PREVIOUS_IMAGE}" ]; then
  echo "[DEPLOY] Stopping existing container: ${CONTAINER_NAME}..."
  docker stop "${CONTAINER_NAME}" >/dev/null 2>&1 || true
  docker rm "${CONTAINER_NAME}" >/dev/null 2>&1 || true
fi

# 4. Start the new release container on Port 80
echo "[DEPLOY] Launching new release container on Port 80..."
DEPLOY_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
docker run -d \
  --name "${CONTAINER_NAME}" \
  --restart unless-stopped \
  -p 80:80 \
  -e DEPLOYED_BY="GitHub-Actions" \
  -e DEPLOY_TIMESTAMP="${DEPLOY_TIME}" \
  -e GIT_SHA="${RELEASE_TAG}" \
  "${TARGET_IMAGE}" >/dev/null

echo "[DEPLOY] Container launched. Waiting 5s for service warm-up..."
sleep 5

# 5. Execute Post-Deployment Health Check Gate
HEALTHCHECK_URL="http://localhost/telemetry.json"
HEALTH_PASSED=false

for attempt in 1 2 3; do
  echo "[HEALTH] Probing ${HEALTHCHECK_URL} (Attempt ${attempt}/3)..."
  if curl -s -f --connect-timeout 3 "${HEALTHCHECK_URL}" >/dev/null; then
    HEALTH_PASSED=true
    break
  fi
  sleep 3
done

if [ "$HEALTH_PASSED" = true ]; then
  echo "=================================================="
  echo " [SUCCESS] Deployment healthy! Active release:     "
  echo " Tag: ${TARGET_IMAGE}                              "
  echo "=================================================="
  curl -s "${HEALTHCHECK_URL}" | jq . || cat "${HEALTHCHECK_URL}"
  exit 0
else
  echo "==================================================" >&2
  echo " [ALERT] Health check failed on new release!      " >&2
  echo " Initiating Automated Rollback Guard...           " >&2
  echo "==================================================" >&2

  docker stop "${CONTAINER_NAME}" >/dev/null 2>&1 || true
  docker rm "${CONTAINER_NAME}" >/dev/null 2>&1 || true

  if [ -n "${PREVIOUS_IMAGE}" ]; then
    echo "[ROLLBACK] Re-instating previous stable image: ${PREVIOUS_IMAGE}..." >&2
    docker run -d \
      --name "${CONTAINER_NAME}" \
      --restart unless-stopped \
      -p 80:80 \
      "${PREVIOUS_IMAGE}" >/dev/null
    echo "[ROLLBACK] Previous version successfully restored." >&2
  else
    echo "[ROLLBACK] No previous image found to restore!" >&2
  fi

  exit 1
fi
