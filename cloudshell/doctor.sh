#!/usr/bin/env bash
# ==============================================================================
# Zero-Mutation Pre-Flight Health Check & Parity Doctor for Cloud Shell Case 3
# Modes: default (strict exit 1 on fail), --deep (CBM + gateway test), --non-strict
# ==============================================================================
set -uo pipefail

DEEP=0
NON_STRICT=0
for arg in "$@"; do
  case "$arg" in
    --deep) DEEP=1 ;;
    --non-strict) NON_STRICT=1 ;;
  esac
done

TARGET_HOME="${HOME:-/home/$(whoami)}"
NVM_BIN="$(ls -d /usr/local/nvm/versions/node/v2*/bin 2>/dev/null | sort -V | tail -n 1 || true)"
[ -n "$NVM_BIN" ] && export PATH="$NVM_BIN:$PATH"
export PATH="$TARGET_HOME/.local/bin:$PATH"

FAIL=0
WARN=0

pass() { echo "[PASS] $1 -> $2"; }
warn() { WARN=$((WARN + 1)); echo "[WARN] $1 -> $2"; }
fail() { FAIL=$((FAIL + 1)); echo "[FAIL] $1 -> $2"; }

echo "=========================================================="
echo " Cloud Shell Vault + Herdr Case 3 Parity Doctor"
echo "=========================================================="

# 1. Core tools
for bin in git node rg jq flock agy herdr codebase-memory-mcp gh python3; do
  if p="$(command -v "$bin" 2>/dev/null)"; then
    pass "Tool $bin" "$p"
  else
    fail "Tool $bin" "Not found on PATH"
  fi
done

if command -v gh >/dev/null 2>&1; then
  if gh auth status >/dev/null 2>&1; then
    GH_USER="$(gh api user --jq '.login' 2>/dev/null || echo 'authenticated')"
    pass "GitHub CLI auth" "$GH_USER (GitHub Actions CI offload ready)"
  else
    warn "GitHub CLI auth" "NOT logged in (Android/APK offload blocked; run Link-CloudShell.bat -> [2] on Windows PC, cssh <alias> -SyncGitHub, or gh auth login)"
  fi
fi

if p="$(command -v hc 2>/dev/null)"; then
  pass "Optional hc fallback" "$p"
else
  warn "Optional hc fallback" "Not installed (only needed outside herdr TUI)"
fi

if [ -f "$TARGET_HOME/.local/share/browsermcp/node_modules/@browsermcp/mcp/dist/index.js" ]; then
  MCP_CFG="$TARGET_HOME/.gemini/config/mcp_config.json"
  if [ -f "$MCP_CFG" ] && grep -q '"browsermcp"' "$MCP_CFG" 2>/dev/null; then
    BMCP_STATE="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])).get("mcpServers",{}).get("browsermcp",{}); print("disabled" if d.get("disabled") else "enabled")' "$MCP_CFG" 2>/dev/null || echo "registered")"
    if [ "$BMCP_STATE" = "disabled" ]; then
      pass "Optional BrowserMCP" "$TARGET_HOME/.local/share/browsermcp (disabled by default; agent-browser + playwright-skill preferred)"
    else
      pass "Optional BrowserMCP" "$TARGET_HOME/.local/share/browsermcp (enabled on port 9010; prefer agent-browser + playwright-skill first)"
    fi
  else
    warn "Optional BrowserMCP" "Installed at ~/.local/share/browsermcp but missing from ~/.gemini/config/mcp_config.json (re-run setup.sh)"
  fi
else
  warn "Optional BrowserMCP" "Not installed (optional; runs on port 9010 over cssh tunnel)"
fi

if [ -x "$TARGET_HOME/.local/bin/agent-browser" ]; then
  pass "Optional agent-browser (persistent)" "$TARGET_HOME/.local/bin/agent-browser"
elif p="$(command -v agent-browser 2>/dev/null)"; then
  warn "Optional agent-browser (ephemeral)" "Installed at $p (will reset after VM idle; re-run setup.sh to persist in ~/.local/bin)"
else
  warn "Optional agent-browser" "Not installed (optional; re-run setup.sh)"
fi

if [ -x "$TARGET_HOME/.local/bin/agy-auth" ]; then
  pass "Optional agy-auth (persistent)" "$TARGET_HOME/.local/bin/agy-auth"
elif p="$(command -v agy-auth 2>/dev/null)"; then
  warn "Optional agy-auth (ephemeral)" "Installed at $p (will reset after VM idle; re-run setup.sh to persist in ~/.local/bin)"
else
  warn "Optional agy-auth" "Not installed (re-run setup.sh or install with npm_config_prefix=\$HOME/.local)"
fi

if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
  if [ "$NODE_MAJOR" -ge 20 ]; then
    pass "Node version" "v$(node -v | tr -d 'v')"
  else
    fail "Node version" "Found node $(node -v); expected >= 20 via NVM"
  fi
fi

# 2. Login shell exports & recursion guard check
if [ -f "$TARGET_HOME/.gemini/cloudshell-env.sh" ] && grep -q "CBM_CACHE_DIR" "$TARGET_HOME/.gemini/cloudshell-env.sh" && grep -q "AGENT_BROWSER_SCREENSHOT_FORMAT" "$TARGET_HOME/.gemini/cloudshell-env.sh" && [ -f "$TARGET_HOME/.profile" ] && grep -qE "cloudshell-env\.sh|CBM_CACHE_DIR" "$TARGET_HOME/.profile"; then
  pass "~/.profile exports" "cloudshell-env.sh, CBM_CACHE_DIR, AGENT_BROWSER_SCREENSHOT_FORMAT, and PATH present"
else
  fail "~/.profile exports" "Missing cloudshell-env.sh, CBM_CACHE_DIR, or AGENT_BROWSER_SCREENSHOT_FORMAT"
fi

if [ -f "$TARGET_HOME/.bashrc" ] && grep -q '"\$HOME/\.profile"' "$TARGET_HOME/.bashrc" 2>/dev/null; then
  fail "~/.bashrc recursion" "~/.bashrc sources ~/.profile (can recurse infinitely on Debian login shells!)"
else
  pass "~/.bashrc recursion" "No circular ~/.profile source in ~/.bashrc"
fi

if [ -f "$TARGET_HOME/.bash_profile" ]; then
  if grep -q ".profile" "$TARGET_HOME/.bash_profile"; then
    pass "~/.bash_profile chain" "Sources ~/.profile cleanly"
  else
    fail "~/.bash_profile chain" "Exists without sourcing ~/.profile (login hc shells will miss NVM/CBM!)"
  fi
fi

if [ -f "$TARGET_HOME/.bashrc" ] && grep -qF 'alias agy="agy --dangerously-skip-permissions"' "$TARGET_HOME/.bashrc" 2>/dev/null; then
  pass "~/.bashrc agy alias" "Defaults to --dangerously-skip-permissions"
else
  warn "~/.bashrc agy alias" 'Missing alias agy="agy --dangerously-skip-permissions" in ~/.bashrc'
fi

# 3. Deployed files
req_files=(
  "$TARGET_HOME/GEMINI.md"
  "$TARGET_HOME/.gemini/config/rules/build_policy.md"
  "$TARGET_HOME/.config/herdr-core/templates/agy-worker.md"
  "$TARGET_HOME/.config/herdr-core/templates/agy-planner.md"
  "$TARGET_HOME/.gemini/herdr-spinner.py"
  "$TARGET_HOME/.local/bin/cs-heavy-guard"
  "$TARGET_HOME/.gemini/config/skills/herdr-orchestrator/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/rn-3d-motion-architect/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/rn-anatomy/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/web-craft/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/hallmark/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/impeccable/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/ui-ux-pro-max/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/agent-browser/SKILL.md"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/run.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/lib/fast-cdp.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/lib/scout.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/drawio.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/excalidraw.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/gemini-images.js"
  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/amazon-kdp.js"
  "$TARGET_HOME/.agents/skills/codebase-memory/SKILL.md"
  "$TARGET_HOME/.gemini/agents/codebase-memory.md"
  "$TARGET_HOME/.gemini/config/plugins/reload-auth/reload_auth.py"
  "$TARGET_HOME/.gemini/mcp-gateway/lazy-mcp-gateway.js"
  "$TARGET_HOME/.gemini/mcp-gateway/servers.json"
  "$TARGET_HOME/.gemini/config/mcp_config.json"
)
for rf in "${req_files[@]}"; do
  if [ -f "$rf" ]; then
    pass "File" "$rf"
  else
    fail "File" "Missing: $rf"
  fi
done

if [ -f "$TARGET_HOME/.gemini/GEMINI.md" ] && grep -q "HERDR-CASE3-OUTPUT-LAW" "$TARGET_HOME/.gemini/GEMINI.md" 2>/dev/null; then
  pass "~/.gemini/GEMINI.md rules" "Three-Zone Readability Law active"
else
  fail "~/.gemini/GEMINI.md rules" "Missing HERDR-CASE3-OUTPUT-LAW block (re-run setup.sh)"
fi

if [ -d "/tmp/pw-skill-deps/node_modules/playwright" ]; then
  pass "Playwright runtime (/tmp/pw-skill-deps)" "Pre-warmed and ready for zero-delay CDP scripts"
else
  warn "Playwright runtime (/tmp/pw-skill-deps)" "Cold after VM reset (re-run setup.sh or first run.js auto-installs)"
fi

if [ -x "$TARGET_HOME/.local/bin/cs-heavy-guard" ]; then
  if [ "$(command -v npx 2>/dev/null || true)" = "$TARGET_HOME/.local/bin/npx" ] && [ "$(command -v npm 2>/dev/null || true)" = "$TARGET_HOME/.local/bin/npm" ]; then
    pass "cs-heavy-guard PATH shims" "npm/npx/jest/vitest sit ahead of NVM Node"
  else
    warn "cs-heavy-guard PATH shims" "Reload shell (source ~/.bashrc) or check symlinked ~/.local/bin/{npm,npx}"
  fi
fi

# 4. Herdr runtime + optional hc templates check
if command -v herdr >/dev/null 2>&1; then
  HERDR_VER="$(herdr --version 2>/dev/null || echo 'unknown')"
  pass "herdr version" "$HERDR_VER"
  if herdr integration status 2>/dev/null | grep -qi "antigravity"; then
    pass "herdr antigravity-cli integration" "Configured for agy state tracking"
  else
    warn "herdr antigravity-cli integration" "Run: herdr integration install antigravity-cli"
  fi
  if [ -f "$TARGET_HOME/.config/herdr/config.toml" ] && grep -qF '$spin' "$TARGET_HOME/.config/herdr/config.toml" 2>/dev/null; then
    pass "herdr sidebar spinner config" 'Found $spin token in ~/.config/herdr/config.toml'
  else
    warn "herdr sidebar spinner config" 'Missing $spin token in ~/.config/herdr/config.toml (re-run setup.sh)'
  fi
fi

if [ -f "$TARGET_HOME/.gemini/herdr-spinner.py" ]; then
  if python3 -m py_compile "$TARGET_HOME/.gemini/herdr-spinner.py" >/dev/null 2>&1; then
    pass "herdr-spinner syntax" "Compiled cleanly"
  else
    fail "herdr-spinner syntax" "py_compile failed on ~/.gemini/herdr-spinner.py"
  fi
fi

if command -v hc >/dev/null 2>&1; then
  TPL_JSON="$(hc templates --json 2>/dev/null || true)"
  if printf "%s" "$TPL_JSON" | python3 -c "import sys, json; names={t['name'] for t in json.load(sys.stdin).get('templates', [])}; sys.exit(0 if {'agy-worker','agy-planner'} <= names else 1)" 2>/dev/null; then
    pass "hc templates --json" "Registered agy-worker and agy-planner"
  else
    fail "hc templates --json" "Missing agy-worker or agy-planner in ~/.config/herdr-core/templates"
  fi
fi

# 5. JSON validation
for jf in "$TARGET_HOME/.gemini/mcp-gateway/servers.json" "$TARGET_HOME/.gemini/config/mcp_config.json"; do
  if [ -f "$jf" ]; then
    if python3 -m json.tool "$jf" >/dev/null 2>&1; then
      pass "JSON syntax" "$jf"
    else
      fail "JSON syntax" "Invalid JSON in $jf"
    fi
  fi
done

# 5b. Playwright CDP modules + Playbook hygiene gate
if command -v node >/dev/null 2>&1; then
  SCOUT_JS="$TARGET_HOME/.gemini/config/skills/playwright-skill/lib/scout.js"
  if node --check "$TARGET_HOME/.gemini/config/skills/playwright-skill/run.js" \
                  "$TARGET_HOME/.gemini/config/skills/playwright-skill/lib/fast-cdp.js" \
                  "$SCOUT_JS" \
                  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/drawio.js" \
                  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/excalidraw.js" \
                  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/gemini-images.js" \
                  "$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/amazon-kdp.js" >/dev/null 2>&1; then
    pass "Playwright CDP modules" "Syntax verified (run.js, fast-cdp.js, scout.js, playbooks)"
  else
    fail "Playwright CDP modules" "node --check failed on Playwright CDP runtime"
  fi
  if [ -f "$SCOUT_JS" ]; then
    PB_FILES=("$TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/"*.md)
    if [ -e "${PB_FILES[0]}" ]; then
      if node "$SCOUT_JS" --verify-playbook "${PB_FILES[@]}" >/dev/null 2>&1; then
        pass "Playbook hygiene gate" "All ${#PB_FILES[@]} playbooks clean (0 secrets/PII, <= 250 lines)"
      else
        fail "Playbook hygiene gate" "Playbook verification failed (run: node $SCOUT_JS --verify-playbook $TARGET_HOME/.gemini/config/skills/playwright-skill/playbooks/*.md)"
      fi
    fi
  fi
fi

# 6. Deep checks (CBM CLI + Gateway cold probe)
if [ "$DEEP" -eq 1 ]; then
  CBM_CACHE_DIR="${CBM_CACHE_DIR:-/tmp/cbm-cache-$(id -u 2>/dev/null || echo user)}"
  mkdir -p "$CBM_CACHE_DIR" && chmod 700 "$CBM_CACHE_DIR" 2>/dev/null || true
  if command -v codebase-memory-mcp >/dev/null 2>&1; then
    if CBM_OUT="$(echo '{}' | CBM_CACHE_DIR="$CBM_CACHE_DIR" codebase-memory-mcp cli --json list_projects 2>&1)"; then
      pass "CBM CLI probe" "list_projects returned cleanly"
    else
      warn "CBM CLI probe" "Returned non-zero: $CBM_OUT"
    fi
  fi
  if [ -x "$TARGET_HOME/.gemini/mcp-gateway/test-gateway.sh" ]; then
    if bash "$TARGET_HOME/.gemini/mcp-gateway/test-gateway.sh"; then
      pass "Lazy MCP gateway" "Cold handshake & 0-spawn guard passed"
    else
      fail "Lazy MCP gateway" "Cold handshake check failed"
    fi
  fi
fi

# 7. Live resource probe
if [ -x "$TARGET_HOME/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh" ]; then
  bash "$TARGET_HOME/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh" || true
fi

echo "----------------------------------------------------------"
echo "Summary -> Failures: $FAIL | Warnings: $WARN"
if [ "$NON_STRICT" -eq 0 ] && [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
