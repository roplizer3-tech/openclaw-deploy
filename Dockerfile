FROM ghcr.io/openclaw/openclaw:2026.11.12

USER root

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      bash ca-certificates curl git procps jq util-linux nginx ttyd htop nano less && \
    rm -f /etc/nginx/sites-enabled/default /etc/nginx/conf.d/default.conf && \
    rm -rf /var/lib/apt/lists/*

COPY --chmod=755 scripts/container-lib.sh /usr/local/lib/container-lib.sh
COPY --chmod=644 scripts/configure.mjs /usr/local/lib/openclaw-configure.mjs
COPY --chmod=755 scripts/start-openclaw.sh /usr/local/bin/start-openclaw.sh

ENV HOME=/data \
    OPENCLAW_HOME=/data \
    OPENCLAW_STATE_DIR=/data/.openclaw \
    OPENCLAW_CONFIG_PATH=/data/.openclaw/openclaw.json \
    OPENCLAW_CONFIG_DIR=/data/.openclaw \
    OPENCLAW_WORKSPACE_DIR=/data/.openclaw/workspace \
    OPENCLAW_GATEWAY_PORT=28789 \
    NODE_OPTIONS="--max-old-space-size=1024" \
    NODE_ENV=production

VOLUME ["/data"]
EXPOSE 18789

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=5 \
  CMD curl -fsS "http://127.0.0.1:${PORT:-18789}/healthz" >/dev/null || exit 1

ENTRYPOINT ["tini", "-s", "--", "/usr/local/bin/start-openclaw.sh"]
