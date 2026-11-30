#!/bin/bash
set -eu

APP_TAG=openclaw
# shellcheck source=/dev/null
. /usr/local/lib/container-lib.sh

STATE_DIR="${OPENCLAW_STATE_DIR:-/data/.openclaw}"
WORKSPACE_DIR="${OPENCLAW_WORKSPACE_DIR:-$STATE_DIR/workspace}"
CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-$STATE_DIR/openclaw.json}"
SECRETS_DIR="/data/.config/openclaw"
TOKEN_FILE="$STATE_DIR/gateway.token"

export HOME=/data
mkdir -p "$STATE_DIR" "$WORKSPACE_DIR" "$SECRETS_DIR"
chmod 700 "$STATE_DIR" "$WORKSPACE_DIR" "$SECRETS_DIR" || true

# Public port (PaaS injects PORT) is owned by nginx; the gateway listens on an internal port.
PUBLIC_PORT="${PORT:-18789}"
APP_PORT="${OPENCLAW_INTERNAL_PORT:-28789}"
export OPENCLAW_GATEWAY_PORT="$APP_PORT"

log "boot: openclaw $(node /app/openclaw.mjs --version 2>/dev/null | head -n1) | uid=$(id -u) | public=:${PUBLIC_PORT} internal=:${APP_PORT}"

setup_swap
start_memory_logger

# Persist gateway token across restarts if not explicitly provided
if [ -z "${OPENCLAW_GATEWAY_TOKEN:-}" ]; then
  if [ -s "$TOKEN_FILE" ]; then
    OPENCLAW_GATEWAY_TOKEN="$(cat "$TOKEN_FILE")"
  else
    OPENCLAW_GATEWAY_TOKEN="$(node -e "console.log(require('node:crypto').randomBytes(24).toString('hex'))")"
    printf '%s' "$OPENCLAW_GATEWAY_TOKEN" > "$TOKEN_FILE"
    chmod 600 "$TOKEN_FILE" || true
    log "init: generated persistent gateway token at $TOKEN_FILE"
  fi
fi
export OPENCLAW_GATEWAY_TOKEN

OPENCLAW_CONFIG_PATH="$CONFIG_PATH" node /usr/local/lib/openclaw-configure.mjs

# Clear stale gateway lock files left by ungraceful container kills (SIGKILL / OOM)
find "$STATE_DIR" /tmp -name 'gateway.*.lock' -delete 2>/dev/null || true

# Web terminal (/terminal/) + reverse proxy in front of the gateway
TERMINAL=0
TERMINAL_PASSWORD_FALLBACK="$OPENCLAW_GATEWAY_TOKEN" start_terminal && TERMINAL=1
start_proxy "$PUBLIC_PORT" "$APP_PORT" "$TERMINAL"

if [ "$#" -gt 0 ]; then
  exec node /app/openclaw.mjs "$@"
fi

exec node /app/openclaw.mjs gateway --bind "${OPENCLAW_GATEWAY_BIND:-lan}" --port "$APP_PORT"
