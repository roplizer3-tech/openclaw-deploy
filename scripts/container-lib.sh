#!/bin/bash
# container-lib.sh — shared helpers for the container entrypoints:
#   * setup_swap          : best-effort swap file (needs CAP_SYS_ADMIN; logs honestly when denied)
#   * start_memory_logger : periodic cgroup memory/swap report to stdout (visible in platform logs)
#   * start_terminal      : password-protected web terminal (ttyd) on 127.0.0.1:7681
#   * start_proxy         : tiny nginx front: PUBLIC_PORT -> app, /terminal/ -> ttyd
# Expects APP_TAG to be set by the caller.

log() { echo "[${APP_TAG:-container}] $*"; }

cg_read() { cat "$1" 2>/dev/null || echo "n/a"; }

setup_swap() {
  local size_mb="${SWAP_SIZE_MB:-1024}" file="${SWAP_FILE:-/data/.swapfile}"
  if [ "$size_mb" = "0" ]; then
    log "swap: disabled (SWAP_SIZE_MB=0)"
    return 0
  fi
  if [ "$(awk 'NR>1 {s+=$3} END {print s+0}' /proc/swaps 2>/dev/null)" -gt 0 ]; then
    log "swap: already active ($(awk 'NR>1 {printf "%s %sKB ", $1, $3}' /proc/swaps))"
    return 0
  fi
  if [ ! -s "$file" ]; then
    rm -f "$file"
    if ! fallocate -l "${size_mb}M" "$file" 2>/dev/null; then
      dd if=/dev/zero of="$file" bs=1M count="$size_mb" status=none 2>/dev/null || {
        log "swap: cannot allocate ${size_mb}MB at $file (disk full or read-only); continuing without swap"
        rm -f "$file"
        return 0
      }
    fi
    chmod 600 "$file"
    mkswap "$file" >/dev/null 2>&1 || { log "swap: mkswap failed; continuing without swap"; rm -f "$file"; return 0; }
  fi
  local err
  if err="$(swapon "$file" 2>&1)"; then
    log "swap: ENABLED ${size_mb}MB at $file | cgroup memory.swap.max=$(cg_read /sys/fs/cgroup/memory.swap.max)"
  else
    log "swap: swapon denied by the platform (${err}); this container has no CAP_SYS_ADMIN. Continuing without swap"
    # Do not keep a useless multi-hundred-MB file on the persistent volume.
    rm -f "$file"
  fi
}

log_memory_once() {
  local ram swap
  ram="$(free -m 2>/dev/null | awk 'NR==2 {printf "ram_used=%sMB ram_total=%sMB", $3, $2}')"
  swap="$(free -m 2>/dev/null | awk 'NR==3 {printf "swap_used=%sMB swap_total=%sMB", $3, $2}')"
  log "mem: cgroup_current=$(cg_read /sys/fs/cgroup/memory.current) cgroup_max=$(cg_read /sys/fs/cgroup/memory.max) peak=$(cg_read /sys/fs/cgroup/memory.peak) ${ram} ${swap}"
}

start_memory_logger() {
  local interval="${MEM_LOG_INTERVAL:-300}"
  log_memory_once
  ( while true; do sleep "$interval"; log_memory_once; done ) &
}

start_terminal() {
  local user="${TERMINAL_USERNAME:-admin}" pass="${TERMINAL_PASSWORD:-${TERMINAL_PASSWORD_FALLBACK:-}}"
  if [ -z "$pass" ]; then
    log "terminal: DISABLED (set TERMINAL_PASSWORD to enable the web terminal at /terminal/)"
    return 1
  fi
  command -v ttyd >/dev/null 2>&1 || { log "terminal: ttyd not installed"; return 1; }
  (
    while true; do
      ttyd -i 127.0.0.1 -p 7681 -b /terminal -c "${user}:${pass}" -w "${HOME:-/data}" -W -t fontSize=14 bash -l
      log "terminal: ttyd exited, restarting in 2s"
      sleep 2
    done
  ) &
  log "terminal: ENABLED at /terminal/ (user=${user})"
  return 0
}

start_proxy() {
  local public_port="$1" app_port="$2" terminal="$3" dir=/tmp/nginx block=""
  mkdir -p "$dir"
  if [ "$terminal" = "1" ]; then
    block='location = /terminal { return 301 /terminal/; }
    location /terminal/ { proxy_pass http://127.0.0.1:7681; }'
  fi
  cat > "$dir/nginx.conf.tpl" <<'EOF'
worker_processes 1;
pid /tmp/nginx/nginx.pid;
error_log /dev/stderr warn;
events { worker_connections 512; }
http {
  access_log off;
  server_tokens off;
  client_body_temp_path /tmp/nginx/body;
  proxy_temp_path /tmp/nginx/proxy;
  fastcgi_temp_path /tmp/nginx/fcgi;
  uwsgi_temp_path /tmp/nginx/uwsgi;
  scgi_temp_path /tmp/nginx/scgi;
  map $http_upgrade $connection_upgrade { default upgrade; '' close; }
  server {
    listen @PUBLIC_PORT@ default_server;
    server_name _;
    client_max_body_size 200m;
    proxy_http_version 1.1;
    proxy_set_header Host $http_host;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_set_header X-Forwarded-For $http_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $http_x_forwarded_proto;
    proxy_read_timeout 3600s;
    proxy_send_timeout 3600s;
    proxy_buffering off;
    @TERMINAL_BLOCK@
    location / { proxy_pass http://127.0.0.1:@APP_PORT@; }
  }
}
EOF
  sed -e "s|@PUBLIC_PORT@|${public_port}|g" -e "s|@APP_PORT@|${app_port}|g" "$dir/nginx.conf.tpl" \
    | awk -v blk="$block" '{ if ($0 ~ /@TERMINAL_BLOCK@/) print blk; else print }' > "$dir/nginx.conf"
  nginx -t -c "$dir/nginx.conf" >/dev/null 2>&1 || { nginx -t -c "$dir/nginx.conf"; log "proxy: invalid nginx config"; return 1; }
  ( while true; do nginx -c "$dir/nginx.conf" -g 'daemon off;'; log "proxy: nginx exited, restarting in 1s"; sleep 1; done ) &
  log "proxy: listening on :${public_port} -> app :${app_port}$( [ "$terminal" = 1 ] && echo ' + /terminal/' )"
}
