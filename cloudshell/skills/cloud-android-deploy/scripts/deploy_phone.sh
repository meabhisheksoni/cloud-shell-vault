#!/usr/bin/env bash
# ==============================================================================
# Zero-Tap ADB Phone Installer & Launcher (Google Cloud Shell -> Physical Phone)
# Keeps all binaries and downloaded APKs strictly in /tmp (0 MB /home bloat).
# ==============================================================================
set -euo pipefail

PKG_NAME="${PKG_NAME:?Set PKG_NAME (e.g. com.rnminimaltest)}"
MAIN_ACTIVITY="${MAIN_ACTIVITY:-.MainActivity}"
GH_REPO="${GH_REPO:-}"
WORKFLOW_FILE="${WORKFLOW_FILE:-android-apk.yml}"
ARTIFACT_NAME="${ARTIFACT_NAME:-rn-minimal-apk}"
OUT_DIR="${OUT_DIR:-/tmp/rn-out}"
APK_PATH="${1:-$OUT_DIR/app.apk}"
METRO_PORT="${METRO_PORT:-8081}"

mkdir -p "$OUT_DIR"

# 1. Install matching Google platform-tools into /tmp on demand
if [ ! -x /tmp/platform-tools/adb ]; then
  echo "[deploy] Installing Google platform-tools (adb) into /tmp/platform-tools..."
  curl -fsSL https://dl.google.com/android/repository/platform-tools-latest-linux.zip -o /tmp/pt.zip
  unzip -qo /tmp/pt.zip -d /tmp
  rm -f /tmp/pt.zip
fi
export PATH="/tmp/platform-tools:$PATH"

# 2. Fetch latest CI APK artifact when no explicit local APK path is supplied
if [ "${1:-}" = "" ] && [ "${SKIP_GH_FETCH:-0}" != "1" ]; then
  if [ -z "$GH_REPO" ]; then
    echo "ERROR: Pass an explicit APK path or set GH_REPO=owner/repo."
    exit 1
  fi
  echo "[deploy] Fetching latest successful '$ARTIFACT_NAME' from $GH_REPO..."
  RUN_ID=$(gh -R "$GH_REPO" run list --workflow "$WORKFLOW_FILE" --status success --limit 1 --json databaseId --jq '.[0].databaseId')
  if [ -z "$RUN_ID" ]; then
    echo "ERROR: No successful GitHub Actions run found for $GH_REPO ($WORKFLOW_FILE)."
    exit 1
  fi
  rm -rf "$OUT_DIR"/*
  gh -R "$GH_REPO" run download "$RUN_ID" -n "$ARTIFACT_NAME" -D "$OUT_DIR"
  # Locate the first .apk inside OUT_DIR if artifact was named differently
  if [ ! -f "$APK_PATH" ]; then
    APK_PATH=$(find "$OUT_DIR" -maxdepth 2 -type f -name '*.apk' | head -n 1)
  fi
fi

if [ -z "$APK_PATH" ] || [ ! -f "$APK_PATH" ]; then
  echo "ERROR: APK not found at ${APK_PATH:-$OUT_DIR}"
  exit 1
fi

# 3. CRITICAL: Guard port 5037 BEFORE calling `adb`, otherwise `adb` auto-spawns
#    a local server on 5037 inside Cloud Shell and blocks ssh -R 5037 forwarding.
if ! (echo > /dev/tcp/127.0.0.1/5037) 2>/dev/null; then
  CS_ACCOUNT=$(gcloud config get-value account 2>/dev/null || echo "<CLOUD_SHELL_EMAIL>")
  echo "ERROR: Port 5037 is not forwarded yet (no SSH tunnel active)."
  echo "Run this on your Windows PowerShell (with USB phone connected):"
  echo "  adb start-server; gcloud cloud-shell ssh --account=$CS_ACCOUNT --command=\"sleep 3600\" --ssh-flag=\"-o\" --ssh-flag=\"UserKnownHostsFile=/dev/null\" --ssh-flag=\"-R\" --ssh-flag=\"127.0.0.1:5037:127.0.0.1:5037\" --ssh-flag=\"-L\" --ssh-flag=\"127.0.0.1:${METRO_PORT}:127.0.0.1:${METRO_PORT}\""
  exit 1
fi

# Warn if a rogue local Cloud Shell adb daemon hijacked 5037
if pgrep -x adb >/dev/null 2>&1; then
  echo "ERROR: Local Cloud Shell 'adb' daemon is running and blocking SSH -R 5037."
  echo "Run: /tmp/platform-tools/adb kill-server && restart local SSH tunnel."
  exit 1
fi

DEVICE=$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')
if [ -z "$DEVICE" ]; then
  echo "ERROR: Port 5037 tunnel is open, but no authorized USB device was detected."
  echo "Check on local PC: adb devices (tap 'Always allow' on phone)."
  exit 1
fi

# 4. Bridge Metro port (preserve custom fallback mapping like tcp:8081->tcp:8082 if already set) + Silent zero-tap install + Launch
if ! adb -s "$DEVICE" reverse --list 2>/dev/null | grep -qE "tcp:${METRO_PORT}[[:space:]]"; then
  adb -s "$DEVICE" reverse "tcp:${METRO_PORT}" "tcp:${METRO_PORT}" >/dev/null 2>&1 || true
fi
echo "[deploy] Installing $APK_PATH silently on $DEVICE..."
adb -s "$DEVICE" install -r -d -g "$APK_PATH"

if [ "${NO_LAUNCH:-0}" = "1" ]; then
  echo "SUCCESS: Installed silently on $DEVICE (NO_LAUNCH=1; skipped foreground launch)."
else
  echo "[deploy] Launching $PKG_NAME/$MAIN_ACTIVITY..."
  adb -s "$DEVICE" shell am force-stop "$PKG_NAME"
  adb -s "$DEVICE" shell am start -n "$PKG_NAME/$MAIN_ACTIVITY"
  sleep 2
  PID=$(adb -s "$DEVICE" shell pidof "$PKG_NAME" || true)
  echo "SUCCESS: Deployed and running on $DEVICE (PID=${PID:-unknown})"
fi
