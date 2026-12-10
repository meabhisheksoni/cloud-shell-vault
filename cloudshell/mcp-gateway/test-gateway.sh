#!/usr/bin/env bash
# Cold-handshake smoke verification for Linux lazy-mcp-gateway.js (0 child spawns).
set -euo pipefail

GW_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GW_JS="$GW_DIR/lazy-mcp-gateway.js"

if [ ! -f "$GW_DIR/servers.json" ]; then
  echo "INFO: servers.json missing; testing with temporary synthetic servers.json in /tmp"
  TMP_DIR="/tmp/gw-smoke-$$"
  mkdir -p "$TMP_DIR/catalog"
  cp "$GW_JS" "$TMP_DIR/"
  cp "$GW_DIR/catalog/codebase-memory-mcp.json" "$TMP_DIR/catalog/"
  sed 's|__CBM_BIN__|codebase-memory-mcp|g' "$GW_DIR/servers.template.json" > "$TMP_DIR/servers.json"
  GW_JS="$TMP_DIR/lazy-mcp-gateway.js"
  trap 'rm -rf "$TMP_DIR"' EXIT
fi

node -e "
const { spawn } = require('child_process');
const gw = spawn('node', [process.argv[1], 'codebase-memory-mcp'], { stdio: ['pipe', 'pipe', 'inherit'] });
const responses = [];
gw.stdout.on('data', d => {
  for (const line of d.toString().split('\n').filter(Boolean)) {
    try { responses.push(JSON.parse(line)); } catch (_) {}
  }
});
gw.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'server/discover' }) + '\n');
gw.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'initialize', params: { protocolVersion: '2024-11-05', capabilities: {}, clientInfo: { name: 'smoke', version: '1.0' } } }) + '\n');
gw.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
gw.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 3, method: 'tools/list', params: {} }) + '\n');
gw.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 4, method: 'ping' }) + '\n');
setTimeout(() => {
  const disc = responses.find(r => r.id === 1);
  const init = responses.find(r => r.id === 2);
  const tools = responses.find(r => r.id === 3);
  const ping = responses.find(r => r.id === 4);
  const toolCount = tools?.result?.tools?.length || 0;
  if (disc?.error?.code !== -32601 || init?.result?.serverInfo?.name !== 'codebase-memory-mcp' || toolCount < 10 || !ping?.result) {
    console.error('FAIL:', { disc, init: init?.result?.serverInfo, toolCount, ping });
    gw.kill();
    process.exit(1);
  }
  console.log('PASS: Cold gateway responded cleanly (' + toolCount + ' cached CBM tools, 0 backend spawns)');
  gw.stdin.end();
  gw.kill();
  process.exit(0);
}, 500);
" "$GW_JS"

if command -v pgrep >/dev/null 2>&1; then
  CBM_PROCS=$(pgrep -xc codebase-memory-mcp 2>/dev/null || true)
  if [ "${CBM_PROCS:-0}" -ne 0 ]; then
    echo "FAIL: Detected $CBM_PROCS running codebase-memory-mcp process(es) during cold handshake" >&2
    exit 1
  fi
fi
