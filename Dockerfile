FROM ghcr.io/openclaw/openclaw:2026.11.12

USER root

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      bash ca-certificates curl git procps python3 jq && \
    rm -rf /var/lib/apt/lists/*

COPY --chmod=755 scripts/start-openclaw.sh /usr/local/bin/start-openclaw.sh

ENV HOME=/data \
    OPENCLAW_HOME=/data \
    OPENCLAW_STATE_DIR=/data/.openclaw \
    OPENCLAW_CONFIG_PATH=/data/.openclaw/openclaw.json \
    OPENCLAW_CONFIG_DIR=/data/.openclaw \
    OPENCLAW_WORKSPACE_DIR=/data/.openclaw/workspace \
    OPENCLAW_GATEWAY_PORT=18789 \
    NODE_OPTIONS="--max-old-space-size=384" \
    NODE_ENV=production

VOLUME ["/data"]
EXPOSE 18789

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=5 \
  CMD ["node", "/app/dist/docker-healthcheck.js"]

ENTRYPOINT ["tini", "-s", "--", "/usr/local/bin/start-openclaw.sh"]
