// Idempotent config applier: merges env-driven settings into openclaw.json on every boot
// without discarding anything the user changed through the Control UI / CLI.
import fs from "node:fs";

const file = process.env.OPENCLAW_CONFIG_PATH;
let cfg = {};
try {
  cfg = JSON.parse(fs.readFileSync(file, "utf8"));
} catch {
  cfg = {};
}
const before = JSON.stringify(cfg);

const csv = (v) => String(v).split(",").map((s) => s.trim()).filter(Boolean);

// Lean default: model providers + common channels + core agent features.
// Everything else (≈150 bundled extensions) stays off to keep RSS low.
const LEAN_PLUGINS = [
  "openai", "anthropic", "openrouter", "google", "groq", "deepseek", "mistral", "xai", "ollama",
  "telegram", "discord", "slack", "whatsapp",
  "codex", "memory-core", "active-memory", "browser", "canvas", "device-pair",
  "document-extract", "duckduckgo", "web-readability", "skill-workshop", "talk-voice",
];

cfg.gateway ??= {};
const g = cfg.gateway;
g.mode ??= "local";
g.bind ??= "lan";
g.port = Number(process.env.OPENCLAW_GATEWAY_PORT || 28789);
g.controlUi = { enabled: true, dangerouslyAllowHostHeaderOriginFallback: true, ...(g.controlUi ?? {}) };
g.auth ??= { mode: "token" };

// The local nginx front (127.0.0.1) always sits in front of the gateway.
const defaultProxies = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10"];
let proxies = process.env.OPENCLAW_TRUSTED_PROXIES
  ? csv(process.env.OPENCLAW_TRUSTED_PROXIES)
  : Array.isArray(g.trustedProxies) && g.trustedProxies.length
    ? g.trustedProxies
    : defaultProxies;
for (const loopback of ["127.0.0.1", "::1"]) {
  if (!proxies.includes(loopback)) proxies = [...proxies, loopback];
}
g.trustedProxies = proxies;

cfg.cron ??= { enabled: true };

cfg.plugins ??= {};
cfg.plugins.entries ??= {};
cfg.plugins.entries["active-memory"] ??= {};
cfg.plugins.entries["active-memory"].enabled ??= true;

const allowEnv = (process.env.OPENCLAW_PLUGINS_ALLOW ?? "").trim();
if (allowEnv === "all") {
  delete cfg.plugins.allow;
} else if (allowEnv) {
  cfg.plugins.allow = csv(allowEnv);
} else if (!Array.isArray(cfg.plugins.allow)) {
  cfg.plugins.allow = LEAN_PLUGINS;
}

if (JSON.stringify(cfg) !== before) {
  fs.writeFileSync(file, JSON.stringify(cfg, null, 2) + "\n", { mode: 0o600 });
  console.log(`[openclaw-init] config updated: port=${g.port} plugins.allow=${cfg.plugins.allow ? cfg.plugins.allow.length + " ids" : "ALL"}`);
} else {
  console.log(`[openclaw-init] config unchanged: port=${g.port} plugins.allow=${cfg.plugins.allow ? cfg.plugins.allow.length + " ids" : "ALL"}`);
}
