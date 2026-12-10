#!/usr/bin/env bash
# ==============================================================================
# Hybrid 4-Core GitHub Codespace APK & Test Builder -> Zero-Tap Phone Deploy
# - Supports 'auto' Codespace lookup/creation + one-time Java 17 & Android SDK setup
# - Uploads uncommitted local edits via tar (0 git commits required)
# - Preserves debug.keystore parity to prevent INSTALL_FAILED_UPDATE_INCOMPATIBLE
# - Immediately stops Codespace on exit to conserve 120 core-hours/month
# ==============================================================================
set -euo pipefail

PROJECT_DIR="${1:?Usage: codespace_build_deploy.sh <project_dir> [codespace_name|auto] [pkg_name] [gradle_task] [--test-only]}"
CODESPACE_NAME="${2:-auto}"
export PKG_NAME="${3:-}"
GRADLE_TASK="${4:-assembleDebug}"
TEST_ONLY=0
for arg in "$@"; do
  [ "$arg" = "--test-only" ] && TEST_ONLY=1
done

PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
VARIANT_DIR=$(echo "$GRADLE_TASK" | sed -E 's/^assemble//' | tr '[:upper:]' '[:lower:]')
REMOTE_WORK="/tmp/cs-build-$(basename "$PROJECT_DIR")"
OUT_DIR="/tmp/rn-out"
KEYSTORE_LOCAL="${KEYSTORE_LOCAL:-$PROJECT_DIR/android/app/debug.keystore}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$OUT_DIR"

if [ "$CODESPACE_NAME" = "auto" ]; then
  CODESPACE_NAME=$(gh codespace list --json name,displayName,state --jq '.[] | select(.displayName=="cloud-android-builder" and (.state!="Deleting" and .state!="Failed")) | .name' | head -n 1 || true)
  if [ -z "$CODESPACE_NAME" ]; then
    GH_REPO=$(git -C "$PROJECT_DIR" remote get-url origin 2>/dev/null | sed -E 's#.*github\.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#' || true)
    if [ -z "$GH_REPO" ]; then
      echo "ERROR: No cloud-android-builder Codespace found and no GitHub origin remote in $PROJECT_DIR to provision one." >&2
      exit 1
    fi
    echo "[codespace] Creating 4-core cloud-android-builder Codespace on $GH_REPO..."
    CODESPACE_NAME=$(gh codespace create -R "$GH_REPO" --retention-period 720h --idle-timeout 30m -d cloud-android-builder --default-permissions | tr -d '[:space:]')
  fi
fi

# Always stop Codespace on exit (even on build failure) to protect 120 core-hour quota
cleanup() {
  if [ -n "${CODESPACE_NAME:-}" ]; then
    echo "[codespace] Stopping $CODESPACE_NAME immediately to preserve 120 core-hour quota..."
    gh codespace stop -c "$CODESPACE_NAME" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

echo "[codespace] Verifying Java 17 & Android SDK on $CODESPACE_NAME..."
ENV_STATUS=$(gh codespace ssh -c "$CODESPACE_NAME" -- "bash -c 'if [ ! -d \$HOME/android-sdk/platforms/android-36 ] || [ ! -d /usr/lib/jvm/java-17-openjdk-amd64 ]; then echo NEEDS_BOOTSTRAP; else echo READY; fi'" | tr -d '\r\n')
if [ "$ENV_STATUS" = "NEEDS_BOOTSTRAP" ]; then
  echo "[codespace] One-time bootstrap of OpenJDK 17 & Android SDK 36 on $CODESPACE_NAME..."
  gh codespace ssh -c "$CODESPACE_NAME" -- "bash -c 'set -e; sudo apt-get update -qq && sudo apt-get install -y -qq openjdk-17-jdk unzip curl; export ANDROID_HOME=\$HOME/android-sdk; mkdir -p \$ANDROID_HOME/cmdline-tools; cd /tmp && curl -fsSL -o cmdline-tools.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip && unzip -q -o cmdline-tools.zip && rm -rf \$ANDROID_HOME/cmdline-tools/latest && mv cmdline-tools \$ANDROID_HOME/cmdline-tools/latest && rm -f cmdline-tools.zip; yes | \$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --licenses >/dev/null 2>&1 || true; \$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager \"platform-tools\" \"platforms;android-36\" \"build-tools;35.0.0\" >/dev/null'"
fi

echo "[codespace] Packing uncommitted workspace (excluding node_modules/build/.gradle)..."
tar -C "$PROJECT_DIR" \
  --exclude='.git' \
  --exclude='node_modules' \
  --exclude='.gradle' \
  --exclude='android/.gradle' \
  --exclude='android/app/build' \
  --exclude='app/build' \
  -czf /tmp/cs-src.tgz .

echo "[codespace] Uploading source archive to $CODESPACE_NAME..."
gh codespace ssh -c "$CODESPACE_NAME" -- "mkdir -p '$REMOTE_WORK'"
gh codespace cp -e -c "$CODESPACE_NAME" /tmp/cs-src.tgz "remote:/tmp/cs-src.tgz"
rm -f /tmp/cs-src.tgz

if [ -f "$KEYSTORE_LOCAL" ]; then
  echo "[codespace] Syncing debug.keystore for signature parity..."
  gh codespace cp -e -c "$CODESPACE_NAME" "$KEYSTORE_LOCAL" "remote:/tmp/shared-debug.keystore"
fi

echo "[codespace] Running incremental Gradle on 4-core/16GB Codespace (test_only=$TEST_ONLY, task=$GRADLE_TASK)..."
gh codespace ssh -c "$CODESPACE_NAME" -- "bash -lc '
  set -euo pipefail
  export ANDROID_HOME=\"\$HOME/android-sdk\"
  export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
  export PATH=\"\$JAVA_HOME/bin:\$ANDROID_HOME/cmdline-tools/latest/bin:\$PATH\"
  cd \"$REMOTE_WORK\"
  tar -xzf /tmp/cs-src.tgz
  rm -f /tmp/cs-src.tgz
  if [ -f /tmp/shared-debug.keystore ]; then
    mkdir -p android/app app
    [ -d android/app ] && cp /tmp/shared-debug.keystore android/app/debug.keystore
    [ -d app ] && cp /tmp/shared-debug.keystore app/debug.keystore
  fi
  [ -f package.json ] && [ ! -d node_modules ] && npm ci --no-audit --no-fund
  ANDROID_DIR=.
  [ -d android ] && ANDROID_DIR=android
  cd \"\$ANDROID_DIR\"
  sed -i \"/^sdk\\.dir=/d\" local.properties 2>/dev/null || true
  echo \"sdk.dir=\$ANDROID_HOME\" >> local.properties
  sed -i \"s/\r\$//\" ./gradlew
  chmod +x ./gradlew
  if [ \"$TEST_ONLY\" = \"1\" ]; then
    ./gradlew testDebugUnitTest -Porg.gradle.caching=true -Pkotlin.incremental=true -Pksp.incremental=true
    exit 0
  fi
  ./gradlew \"$GRADLE_TASK\" -Porg.gradle.caching=true -Pkotlin.incremental=true -Pksp.incremental=true
  APK=\$(find app/build/outputs/apk/\"$VARIANT_DIR\" -maxdepth 2 -name \"*.apk\" | head -n 1)
  cp \"\$APK\" /tmp/cs-built.apk
'"

if [ "$TEST_ONLY" = "1" ]; then
  echo "SUCCESS: Codespace unit tests passed on $CODESPACE_NAME."
  exit 0
fi

if [ -z "$PKG_NAME" ]; then
  echo "ERROR: Pass Android applicationId as 3rd argument when deploying APK." >&2
  exit 1
fi

echo "[codespace] Fetching raw APK (no ZIP wrapper) into $OUT_DIR/app.apk..."
rm -f "$OUT_DIR/app.apk"
gh codespace cp -e -c "$CODESPACE_NAME" "remote:/tmp/cs-built.apk" "$OUT_DIR/app.apk"

# Trap handles gh codespace stop; deploy immediately to USB phone over -R 5037
SKIP_GH_FETCH=1 "$SCRIPT_DIR/deploy_phone.sh" "$OUT_DIR/app.apk"
