#!/usr/bin/env bash
# ==============================================================================
# Zero-Bloat Cloud Shell Metro Bundler (Runs node_modules strictly in /tmp)
# Syncs clean source edits from /home -> /tmp every 1s for 1-2s Fast Refresh.
# ==============================================================================
set -euo pipefail

SRC_DIR="${1:?Usage: start_metro.sh <project_dir_in_home>}"
APP_NAME=$(basename "$SRC_DIR")
WORK_DIR="${WORK_DIR:-/tmp/${APP_NAME}-work}"
METRO_PORT="${METRO_PORT:-8081}"

# Prepend NVM Node >= 22 if present so older /usr/bin/node never shadows npx/node
NVM_BIN=$(ls -d /usr/local/nvm/versions/node/v2*/bin 2>/dev/null | sort -V | tail -n 1 || true)
if [ -n "$NVM_BIN" ]; then
  export PATH="$NVM_BIN:$PATH"
fi
export npm_config_cache="/tmp/.npm-cache"

mkdir -p "$WORK_DIR"

sync_sources() {
  tar -C "$SRC_DIR" \
    --exclude='.git' \
    --exclude='node_modules' \
    --exclude='android/.gradle' \
    --exclude='android/app/build' \
    -cf - . | tar -C "$WORK_DIR" -xf -
}

sync_sources

if [ ! -d "$WORK_DIR/node_modules" ]; then
  echo "[metro] Installing dependencies into $WORK_DIR/node_modules..."
  (cd "$WORK_DIR" && npm ci --no-audit --no-fund)
fi

(
  LAST_SUM=""
  while true; do
    CUR_SUM=$(find "$SRC_DIR" -maxdepth 4 -type f \( -name '*.tsx' -o -name '*.ts' -o -name '*.jsx' -o -name '*.js' -o -name '*.json' \) -printf '%T@ %p\n' 2>/dev/null | sort | sha256sum | cut -d' ' -f1)
    if [ "$CUR_SUM" != "$LAST_SUM" ] && [ -n "$LAST_SUM" ]; then
      sync_sources
    fi
    LAST_SUM="$CUR_SUM"
    sleep 1
  done
) &
WATCH_PID=$!
trap 'kill "$WATCH_PID" 2>/dev/null || true' EXIT

echo "[metro] Starting Metro on port $METRO_PORT from $WORK_DIR (Node $(node -v))..."
cd "$WORK_DIR"
exec npx react-native start --port "$METRO_PORT" --reset-cache
