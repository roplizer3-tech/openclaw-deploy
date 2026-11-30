#!/bin/sh
set -eu

STATE_DIR="${OPENCLAW_STATE_DIR:-/home/node/.openclaw}"
WORKSPACE_DIR="${OPENCLAW_WORKSPACE_DIR:-$STATE_DIR/workspace}"
CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-$STATE_DIR/openclaw.json}"
SECRETS_DIR="/home/node/.config/openclaw"
TOKEN_FILE="$STATE_DIR/gateway.token"

mkdir -p "$STATE_DIR" "$WORKSPACE_DIR" "$SECRETS_DIR"
chmod 700 "$STATE_DIR" "$WORKSPACE_DIR" "$SECRETS_DIR" || true

# Support PaaS PORT injection (Cranl, Railway, Render, Fly, etc.)
GATEWAY_PORT="${PORT:-${OPENCLAW_GATEWAY_PORT:-18789}}"
export OPENCLAW_GATEWAY_PORT="$GATEWAY_PORT"

# Persist gateway token across restarts if not explicitly provided
if [ -z "${OPENCLAW_GATEWAY_TOKEN:-}" ]; then
  if [ -s "$TOKEN_FILE" ]; then
    OPENCLAW_GATEWAY_TOKEN="$(cat "$TOKEN_FILE")"
  else
    OPENCLAW_GATEWAY_TOKEN="$(node -e "console.log(require('node:crypto').randomBytes(24).toString('hex'))")"
    printf '%s' "$OPENCLAW_GATEWAY_TOKEN" > "$TOKEN_FILE"
    chmod 600 "$TOKEN_FILE" || true
    echo "[openclaw-init] Generated persistent gateway token at $TOKEN_FILE"
  fi
fi
export OPENCLAW_GATEWAY_TOKEN

# Seed default persistent config on first boot (never overwrites user config)
if [ ! -f "$CONFIG_PATH" ]; then
  node -e '
    const fs = require("node:fs");
    const cfg = {
      gateway: {
        mode: "local",
        bind: "lan",
        port: Number(process.env.OPENCLAW_GATEWAY_PORT || 18789),
        trustedProxies: ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10", "127.0.0.1", "::1"],
        controlUi: {
          enabled: true,
          dangerouslyAllowHostHeaderOriginFallback: true
        },
        auth: {
          mode: "token"
        }
      },
      cron: {
        enabled: true
      },
      plugins: {
        entries: {
          "active-memory": {
            enabled: true
          }
        }
      }
    };
    fs.writeFileSync(process.argv[1], JSON.stringify(cfg, null, 2) + "\n", { mode: 0o600 });
  ' "$CONFIG_PATH"
  echo "[openclaw-init] Created initial config at $CONFIG_PATH"
else
  # Ensure trustedProxies is populated if missing (needed behind PaaS reverse proxies)
  node -e '
    const fs = require("node:fs");
    const p = process.argv[1];
    const cfg = JSON.parse(fs.readFileSync(p, "utf8"));
    cfg.gateway = cfg.gateway || {};
    if (!Array.isArray(cfg.gateway.trustedProxies) || cfg.gateway.trustedProxies.length === 0) {
      cfg.gateway.trustedProxies = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10", "127.0.0.1", "::1"];
      fs.writeFileSync(p, JSON.stringify(cfg, null, 2) + "\n", { mode: 0o600 });
      console.log("[openclaw-init] Added default gateway.trustedProxies to " + p);
    }
  ' "$CONFIG_PATH"
fi

# Clear stale gateway lock files left by ungraceful container kills (SIGKILL / OOM)
find "$STATE_DIR" /tmp -name 'gateway.*.lock' -delete 2>/dev/null || true

if [ "$#" -gt 0 ]; then
  exec node /app/openclaw.mjs "$@"
fi

exec node /app/openclaw.mjs gateway --bind "${OPENCLAW_GATEWAY_BIND:-lan}" --port "$GATEWAY_PORT"
