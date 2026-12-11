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
WORKFLOW_OVERRIDE="${WORKFLOW_FILE:-}"
WORKFLOW_FILE=""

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

resolve_workflow_file() {
  local wf_dir="$PROJECT_DIR/.github/workflows"
  [ -d "$wf_dir" ] || return 1
  if [ -n "$WORKFLOW_OVERRIDE" ] && [ -f "$wf_dir/$WORKFLOW_OVERRIDE" ]; then
    WORKFLOW_FILE="$WORKFLOW_OVERRIDE"
    return 0
  fi
  for cand in ci-verify.yml android-apk.yml android-release.yml ci.yml test.yml; do
    if [ -f "$wf_dir/$cand" ]; then
      WORKFLOW_FILE="$cand"
      return 0
    fi
  done
  local first_dispatch
  first_dispatch="$(grep -lE 'workflow_dispatch' "$wf_dir"/*.yml "$wf_dir"/*.yaml 2>/dev/null | head -n 1 || true)"
  if [ -n "$first_dispatch" ]; then
    WORKFLOW_FILE="$(basename "$first_dispatch")"
    return 0
  fi
  local first_any
  first_any="$(ls "$wf_dir"/*.yml "$wf_dir"/*.yaml 2>/dev/null | head -n 1 || true)"
  if [ -n "$first_any" ]; then
    WORKFLOW_FILE="$(basename "$first_any")"
    return 0
  fi
  return 1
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
  if ! resolve_workflow_file; then
    echo "ERROR: No workflow YAML found in $PROJECT_DIR/.github/workflows/; copy assets/android-apk.yml first." >&2
    exit 1
  fi
  local wf_path="$PROJECT_DIR/.github/workflows/$WORKFLOW_FILE"
  local gh_repo branch dirty sha run_id has_test_only has_dispatch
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

  has_dispatch=0
  grep -qE 'workflow_dispatch' "$wf_path" 2>/dev/null && has_dispatch=1
  has_test_only=0
  grep -qE '^[[:space:]]*test_only:' "$wf_path" 2>/dev/null && has_test_only=1

  run_id=""
  if [ "$has_dispatch" -eq 1 ]; then
    if [ "$has_test_only" -eq 1 ]; then
      gh workflow run "$WORKFLOW_FILE" -R "$gh_repo" --ref "$branch" -f test_only=true >/dev/null 2>&1 || true
    else
      run_id="$(gh run list -R "$gh_repo" --workflow "$WORKFLOW_FILE" --commit "$sha" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
      if [ -z "$run_id" ] || [ "$run_id" = "null" ]; then
        echo "[verify] WARN: $WORKFLOW_FILE lacks 'test_only' input; triggering default workflow (add test_only gating for fast JS CI)." >&2
        gh workflow run "$WORKFLOW_FILE" -R "$gh_repo" --ref "$branch" >/dev/null 2>&1 || true
      fi
    fi
  fi

  for wait_s in 2 3 4; do
    sleep "$wait_s"
    run_id="$(gh run list -R "$gh_repo" --workflow "$WORKFLOW_FILE" --commit "$sha" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
    [ -n "$run_id" ] && [ "$run_id" != "null" ] && break
    run_id="$(gh run list -R "$gh_repo" --workflow "$WORKFLOW_FILE" --branch "$branch" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
    [ -n "$run_id" ] && [ "$run_id" != "null" ] && break
  done
  if [ -z "$run_id" ] || [ "$run_id" = "null" ]; then
    echo "ERROR: No GitHub Actions run found for $gh_repo ($WORKFLOW_FILE on $branch @ $sha)." >&2
    exit 1
  fi
  echo "[verify] Watching CI run $run_id ($WORKFLOW_FILE on $gh_repo @ ${sha:0:7})..."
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
RES_STATUS="${RES_STATUS:-GREEN}"
RES_CORES="${RES_CORES:-2}"
RES_LOAD1="${RES_LOAD1:-0}"
RES_CPU_PCT="${RES_CPU_PCT:-0}"
RES_MEM_AVAIL_MB="${RES_MEM_AVAIL_MB:-0}"
RES_SWAP_MB="${RES_SWAP_MB:-0}"
RES_HEAVY_PROCS="${RES_HEAVY_PROCS:-0}"
echo "[verify] Cloud Shell Audit ($REPO_KEY / $APP_NAME): $RES_STATUS (Cores=$RES_CORES, CPU=${RES_CPU_PCT}%, Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB, Swap=${RES_SWAP_MB}MB, Heavy=$RES_HEAVY_PROCS)"

if [ "$FORCE_CI" -eq 1 ]; then
  offload_to_ci "--ci flag specified"
fi

# Pure Kotlin/Android verification offloads by default (Gradle+kotlinc daemons saturate 2 vCPU / 0 B Swap)
if [ "$HAS_GRADLE" -eq 1 ] && [ "$HAS_JS" -eq 0 ] && [ "$FORCE_LOCAL" -eq 0 ]; then
  offload_to_ci "Kotlin/Gradle project on ${RES_CORES}-vCPU / ${RES_SWAP_MB}MB-swap Cloud Shell"
fi

if [ "$FORCE_LOCAL" -eq 0 ]; then
  if [ "${RES_HEAVY_PROCS:-0}" -ge 1 ]; then
    offload_to_ci "Active heavy process already running (Heavy=$RES_HEAVY_PROCS, CPU=${RES_CPU_PCT:-0}%)"
  fi
  if [ "${RES_CPU_PCT:-0}" -ge 80 ] || [ "$RES_STATUS" = "RED" ]; then
    offload_to_ci "Cloud Shell high pressure ($RES_STATUS, CPU=${RES_CPU_PCT:-0}%, Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB)"
  fi
  AMBER_LOAD=$(awk -v s="$RES_STATUS" -v l="$RES_LOAD1" -v c="$RES_CORES" 'BEGIN {print (s == "AMBER" && l >= c * 1.0) ? 1 : 0}')
  if [ "$AMBER_LOAD" -eq 1 ]; then
    offload_to_ci "AMBER load contention (Load1=$RES_LOAD1 >= ${RES_CORES}.0)"
  fi
elif [ "$RES_STATUS" = "RED" ]; then
  offload_to_ci "Cloud Shell RED pressure (Load1=$RES_LOAD1, MemAvail=${RES_MEM_AVAIL_MB}MB)"
fi

LOCK_FILE="/tmp/cs-heavy-verify.lock"
if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK_FILE"
  if ! flock -w 5 9; then
    offload_to_ci "Verification lock busy >5s (concurrent session)"
  fi
fi

load_probe
if [ "$RES_STATUS" = "RED" ] || [ "${RES_HEAVY_PROCS:-0}" -ge 1 ] || [ "${RES_CPU_PCT:-0}" -ge 80 ]; then
  command -v flock >/dev/null 2>&1 && flock -u 9 || true
  offload_to_ci "Post-lock pressure ($RES_STATUS, Heavy=${RES_HEAVY_PROCS:-0}, CPU=${RES_CPU_PCT:-0}%, Load1=$RES_LOAD1)"
fi

# Release guard only for child checks run strictly under held /tmp/cs-heavy-verify.lock
export CLOUD_VERIFY_BYPASS_GUARD=1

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
