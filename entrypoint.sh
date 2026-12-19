#!/bin/sh
set -eu

# ==============================================================================
# OpsTrack Container Entrypoint - Zero-Touch CD Edition
# Generates runtime telemetry capturing Git SHA and CD deployment provenance
# ==============================================================================

TARGET_DIR="/usr/share/nginx/html"
NOW=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
CONTAINER_HOST=$(hostname 2>/dev/null || echo "ec2-worker-node")

cat << EOF > "${TARGET_DIR}/telemetry.json"
{
  "environment": "${ENVIRONMENT:-AWS-PRODUCTION}",
  "git_commit_sha": "${GIT_SHA:-${GIT_COMMIT_SHA:-local-dev}}",
  "deployed_by": "${DEPLOYED_BY:-GitHub-Actions-Robot}",
  "deploy_timestamp": "${DEPLOY_TIMESTAMP:-${BUILD_TIMESTAMP:-$NOW}}",
  "container_hostname": "${CONTAINER_HOST}",
  "rollback_guard": "ARMED",
  "status": "HEALTHY",
  "generated_at": "${NOW}"
}
EOF

echo "[ENTRYPOINT] Active release telemetry registered at ${TARGET_DIR}/telemetry.json"
cat "${TARGET_DIR}/telemetry.json"

exec "$@"
