# ==============================================================================
# OpsTrack Zero-Touch CD Edition - Production Container Image
# Base: Alpine Linux with Nginx 1.27
# ==============================================================================

FROM nginx:1.27-alpine

LABEL maintainer="DevOps Release Engineering <release@opstrack.internal>"
LABEL description="OpsTrack Zero-Touch Continuous Deployment web application"

# Build Arguments
ARG GIT_COMMIT_SHA="local-dev"
ARG BUILD_TIMESTAMP="unknown"

# Environment Variables
ENV GIT_COMMIT_SHA=${GIT_COMMIT_SHA} \
    BUILD_TIMESTAMP=${BUILD_TIMESTAMP} \
    ENVIRONMENT="AWS-PRODUCTION"

# Install curl and jq for health checking
RUN apk add --no-cache curl jq

# Copy static assets and entrypoint hook
COPY index.html /usr/share/nginx/html/index.html
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 80

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost/telemetry.json || exit 1

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["nginx", "-g", "daemon off;"]
