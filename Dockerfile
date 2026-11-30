FROM ghcr.io/openclaw/openclaw:2026.11.12

COPY --chmod=755 scripts/start-openclaw.sh /usr/local/bin/start-openclaw.sh

ENV HOME=/home/node \
    OPENCLAW_HOME=/home/node \
    OPENCLAW_STATE_DIR=/home/node/.openclaw \
    OPENCLAW_CONFIG_PATH=/home/node/.openclaw/openclaw.json \
    OPENCLAW_CONFIG_DIR=/home/node/.openclaw \
    OPENCLAW_WORKSPACE_DIR=/home/node/.openclaw/workspace \
    OPENCLAW_GATEWAY_PORT=18789 \
    NODE_OPTIONS="--max-old-space-size=768" \
    NODE_ENV=production

EXPOSE 18789

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=5 \
  CMD ["node", "/app/dist/docker-healthcheck.js"]

ENTRYPOINT ["tini", "-s", "--", "/usr/local/bin/start-openclaw.sh"]
