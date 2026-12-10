#!/usr/bin/env bash
# ==============================================================================
# Anti-Fragile Cloud Shell Admission-Controlled Verification Router
# - Audits CPU, RAM, and active contention via resource_probe.sh BEFORE spawning tests
# - Reuses shared /tmp/<repo>-deps/node_modules (when lockfile matches) in a freshly
#   cleaned /tmp/<repo>-verify directory so worktrees never leak ghost files or spam npm ci
# - Routes Kotlin/Gradle tests and saturated CPU/RAM checks to GitHub Actions
# ==============================================================================
set -euo pipefail

PROJECT_DIR="."
FORCE_CI=0
FORCE_LOCAL=0
AUTO_PUSH=0
WORKFLOW_FILE="${WORKFLOW_FILE:-android-apk.yml}"

while [ $# -gt 0 ]; do
  case "$1" in
    --ci) FORCE_CI=1; shift ;;
    --force-local) FORCE_LOCAL=1; shift ;;
    --auto-push) AUTO_PUSH=1; shift ;;
    *) PROJECT_DIR="$1"; shift ;;
  esac
done

PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
APP_NAME="$(basename "$PROJECT_DIR")"

# Resolve shared git repo name even when called on .herdr-orch/wt-<slug>
COMMON_GIT_DIR="$(git -C "$PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
if [ -n "$COMMON_GIT_DIR" ] && [ -d "$COMMON_GIT_DIR" ]; then
  REPO_ROOT_REAL="$(dirname "$COMMON_GIT_DIR")"
  REPO_KEY="$(basename "$REPO_ROOT_REAL")"
else
  REPO_ROOT_REAL="$PROJECT_DIR"
  REPO_KEY="$APP_NAME"
fi

PROBE_SCRIPT="${PROBE_SCRIPT:-$HOME/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh}"
if [ ! -x "$PROBE_SCRIPT" ]; then
  PROBE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/zero-bloat-cloud/scripts/resource_probe.sh"
fi

load_probe() {
  eval "$(bash "$PROBE_SCRIPT" --env)"
}

offload_to_ci() {
  local reason="$1"
  echo "[verify] OFFLOAD -> GitHub Actions ($reason)"
  cd "$PROJECT_DIR"
  if ! command -v gh >/dev/null 2>&1 || ! gh auth status >/dev/null 2>&1; then
    cat >&2 <<'EOF'
====================================================================
STOP: Cloud offload requested, but GitHub CLI (gh) is NOT logged in.
Do NOT fall back to local Cloud Shell ./gradlew or /tmp APK builds
(2 vCPU / 0 B Swap will hit 100% CPU and crash this VM).

Fix in 1 step:
  - Recommended (auto-authenticates ALL Cloud Shells forever):
    Double-click Link-CloudShell.bat -> [2] Setup 1-Time GitHub Auth
    (or run from Windows PowerShell: cssh <alias> -SyncGitHub)
  - Or run once here:
    gh auth login -h github.com -p https -w -s repo,workflow,codespace
====================================================================
EOF
    exit 1
  fi
  if [ ! -f ".github/workflows/$WORKFLOW_FILE" ]; then
    echo "ERROR: .github/workflows/$WORKFLOW_FILE missing in $PROJECT_DIR; copy assets/$WORKFLOW_FILE first." >&2
    exit 1
  fi
  local gh_repo branch dirty sha run_id
  gh_repo="$(git remote get-url origin 2>/dev/null | sed -E 's#.*github\.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#' || true)"
  if [ -z "$gh_repo" ]; then
    echo "ERROR: No GitHub origin remote found in $PROJECT_DIR for CI verification." >&2
    exit 1
  fi
  branch="$(git rev-parse --abbrev-ref HEAD)"
  dirty="$(git status --porcelain)"
  if [ -n "$dirty" ]; then
    if [ "$AUTO_PUSH" -eq 1 ] && [ "$branch" != "main" ] && [ "$branch" != "master" ]; then
      git add -A
      git commit -m "chore(ci): verify snapshot"
    else
      echo "ERROR: Uncommitted changes present on '$branch'. Commit/push (or pass --auto-push on orch/* branch, or use Codespaces) before CI verification." >&2
      exit 1
    fi
  fi
  git push origin "$branch"
  sha="$(git rev-parse HEAD)"
  sleep 4
  run_id="$(gh run list -R "$gh_repo" --commit "$sha" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
  if [ -z "$run_id" ] || [ "$run_id" = "null" ]; then
    gh workflow run "$WORKFLOW_FILE" -R "$gh_repo" --ref "$branch" -f test_only=true >/dev/null 2>&1 || true
    sleep 4
    run_id="$(gh run list -R "$gh_repo" --branch "$branch" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
  fi
  if [ -z "$run_id" ] || [ "$run_id" = "null" ]; then
    echo "ERROR: No GitHub Actions run found for $gh_repo ($branch @ $sha)." >&2
    exit 1
  fi
  echo "[verify] Watching CI run $run_id ($gh_repo @ ${sha:0:7})..."
  gh run watch "$run_id" -R "$gh_repo" --exit-status
  echo "SUCCESS: CI verification passed ($run_id). Note: clean up temporary remote branches (e.g. git push origin --delete $branch) after merge."
  exit 0
}

HAS_JS=0
HAS_GRADLE=0
[ -f "$PROJECT_DIR/package.json" ] && HAS_JS=1
{ [ -f "$PROJECT_DIR/gradlew" ] || [ -f "$PROJECT_DIR/android/gradlew" ]; } && HAS_GRADLE=1

if [ "$HAS_JS" -eq 0 ] && [ "$HAS_GRADLE" -eq 0 ]; then
  echo "ERROR: Neither package.json nor gradlew found in $PROJECT_DIR" >&2
  exit 1
fi

load_probe
echo "[verify] Cloud Shell Audit ($REPO_KEY / $APP_NAME): $RES_STATUS (Cores=$RES_CORES, Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB, Swap=${RES_SWAP_MB}MB, Heavy=$RES_HEAVY_PROCS)"

if [ "$FORCE_CI" -eq 1 ]; then
  offload_to_ci "--ci flag specified"
fi

# Pure Kotlin/Android verification offloads by default (Gradle+kotlinc daemons saturate 2 vCPU / 0 B Swap)
if [ "$HAS_GRADLE" -eq 1 ] && [ "$HAS_JS" -eq 0 ] && [ "$FORCE_LOCAL" -eq 0 ]; then
  offload_to_ci "Kotlin/Gradle project on ${RES_CORES}-vCPU / ${RES_SWAP_MB}MB-swap Cloud Shell"
fi

if [ "$RES_STATUS" = "RED" ]; then
  offload_to_ci "Cloud Shell RED pressure (Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB)"
fi

LOCK_FILE="/tmp/cs-heavy-verify.lock"
if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK_FILE"
  if ! flock -w 15 9; then
    offload_to_ci "Verification lock busy >15s (concurrent Herdr workers)"
  fi
fi

load_probe
if [ "$RES_STATUS" = "RED" ]; then
  command -v flock >/dev/null 2>&1 && flock -u 9 || true
  offload_to_ci "Post-lock RED pressure (Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB)"
fi

if [ "$HAS_JS" -eq 1 ]; then
  NVM_BIN=$(ls -d /usr/local/nvm/versions/node/v2*/bin 2>/dev/null | sort -V | tail -n 1 || true)
  [ -n "$NVM_BIN" ] && export PATH="$NVM_BIN:$PATH"
  export npm_config_cache="/tmp/npm-cache"

  DEPS_DIR="/tmp/${REPO_KEY}-deps"
  WORK_DIR="/tmp/${REPO_KEY}-verify"
  mkdir -p "$DEPS_DIR"
  rm -rf "$WORK_DIR"
  mkdir -p "$WORK_DIR"

  tar -C "$PROJECT_DIR" \
    --exclude='.git' \
    --exclude='node_modules' \
    --exclude='android/.gradle' \
    --exclude='android/app/build' \
    -cf - . | tar -C "$WORK_DIR" -xf -

  cd "$WORK_DIR"

  # Compute lockfile/manifest hash so shared deps never drift across branches
  LOCK_FILE_CAND="$WORK_DIR/package-lock.json"
  [ ! -f "$LOCK_FILE_CAND" ] && LOCK_FILE_CAND="$WORK_DIR/package.json"
  CUR_LOCK_HASH="$(sha256sum "$LOCK_FILE_CAND" | awk '{print $1}')"
  SHARED_HASH="$(cat "$DEPS_DIR/.lockhash" 2>/dev/null || true)"

  if [ -d "$DEPS_DIR/node_modules" ] && [ "$CUR_LOCK_HASH" = "$SHARED_HASH" ]; then
    ln -sfn "$DEPS_DIR/node_modules" "$WORK_DIR/node_modules"
  elif [ ! -d "$DEPS_DIR/node_modules" ]; then
    echo "[verify] Priming shared JS deps in $DEPS_DIR..."
    cp "$WORK_DIR/package.json" "$DEPS_DIR/package.json"
    [ -f "$WORK_DIR/package-lock.json" ] && cp "$WORK_DIR/package-lock.json" "$DEPS_DIR/package-lock.json"
    (cd "$DEPS_DIR" && (timeout 180s npm ci --no-audit --no-fund || timeout 180s npm install --no-audit --no-fund))
    printf "%s\n" "$CUR_LOCK_HASH" > "$DEPS_DIR/.lockhash"
    ln -sfn "$DEPS_DIR/node_modules" "$WORK_DIR/node_modules"
  else
    echo "[verify] Lockfile changed in $APP_NAME; installing isolated deps in $WORK_DIR..."
    timeout 180s npm ci --no-audit --no-fund || timeout 180s npm install --no-audit --no-fund
  fi

  NODE_HEAP=1024
  [ "$RES_STATUS" = "AMBER" ] && NODE_HEAP=768
  export NODE_OPTIONS="--max-old-space-size=$NODE_HEAP"
  if [ -f tsconfig.json ]; then
    echo "[verify] Running tsc --noEmit (heap=${NODE_HEAP}MB)..."
    timeout 90s npx tsc --noEmit
  fi
  if grep -q '"test"' package.json; then
    echo "[verify] Running Jest serially (--runInBand, heap=${NODE_HEAP}MB)..."
    timeout 120s npm test -- --watchAll=false --runInBand
  fi
  echo "SUCCESS: Local /tmp JS verification passed ($RES_STATUS, clean /tmp/${REPO_KEY}-verify)."
  exit 0
fi

# Explicit --force-local Kotlin unit test path (only reached if GREEN and forced)
if [ "$HAS_GRADLE" -eq 1 ] && [ "$FORCE_LOCAL" -eq 1 ]; then
  if [ "$RES_STATUS" != "GREEN" ]; then
    offload_to_ci "Kotlin --force-local refused under $RES_STATUS pressure"
  fi
  export GRADLE_USER_HOME="/tmp/.gradle"
  export ANDROID_USER_HOME="/tmp/.android"
  cd "$PROJECT_DIR"
  trap './gradlew --stop >/dev/null 2>&1 || true' EXIT
  chmod +x ./gradlew
  timeout 240s ./gradlew testDebugUnitTest --no-daemon --max-workers=1 \
    -Dorg.gradle.jvmargs=-Xmx1536m \
    -Dkotlin.compiler.execution.strategy=in-process
  echo "SUCCESS: Local capped Kotlin unit tests passed."
fi
