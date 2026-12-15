#!/usr/bin/env bash
# ==============================================================================
# Google Cloud Shell Vault - Autonomous 8-Layer Linux AI & Herdr Case 3 Setup
# Deploys zero-bloat Cloud Shell policies, headless Herdr (`hc`), CBM (`CLI +
# pgid-safe lazy-mcp-gateway.js`), agy-auth + /reload-auth, templates, skills,
# and login-shell safe PATH/tmp redirections.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_HOME="${HOME:-/home/$(whoami)}"
PROJECT_TARGET=""
SKIP_TOOLS=0

while [ $# -gt 0 ]; do
  case "$1" in
    --skip-tools) SKIP_TOOLS=1; shift ;;
    *) PROJECT_TARGET="$1"; shift ;;
  esac
done

TS="$(date +%Y%m%d-%H%M%S)"
umask 0022
NVM_BIN="$(ls -d /usr/local/nvm/versions/node/v2*/bin 2>/dev/null | sort -V | tail -n 1 || true)"
[ -n "$NVM_BIN" ] && export PATH="$NVM_BIN:$PATH"
mkdir -p "$TARGET_HOME/.local/bin"
chmod 755 "$TARGET_HOME/.local" "$TARGET_HOME/.local/bin" 2>/dev/null || true
export PATH="$TARGET_HOME/.local/bin:$PATH"
export npm_config_cache="/tmp/npm-cache"
CBM_UID="$(id -u 2>/dev/null || echo user)"
export CBM_CACHE_DIR="/tmp/cbm-cache-$CBM_UID"
export CBM_MEM_BUDGET_MB="512"
mkdir -p "$CBM_CACHE_DIR" && chmod 700 "$CBM_CACHE_DIR" 2>/dev/null || true

echo "=================================================================="
echo " Deploying Google Cloud Shell Vault + Herdr Case 3 (Linux)"
echo "=================================================================="

# ------------------------------------------------------------------------------
# [1/8] User Home Root & Global Rules (~/GEMINI.md & rules/build_policy.md)
# ------------------------------------------------------------------------------
echo "--> [1/8] Deploying ~/GEMINI.md, ~/.gemini/GEMINI.md, and ~/.gemini/config/rules/build_policy.md..."
if [ -f "$TARGET_HOME/GEMINI.md" ] && ! grep -q "HERDR-CASE3-CORE-RULES" "$TARGET_HOME/GEMINI.md" 2>/dev/null; then
  cp "$TARGET_HOME/GEMINI.md" "$TARGET_HOME/GEMINI.md.bak-$TS"
fi
cp "$SCRIPT_DIR/GEMINI.md" "$TARGET_HOME/GEMINI.md"
mkdir -p "$TARGET_HOME/.gemini/config/rules"
cp "$SCRIPT_DIR/rules/GEMINI.md" "$TARGET_HOME/.gemini/config/rules/build_policy.md"
export TARGET_HOME SCRIPT_DIR
python3 - <<'PY'
import os, re
from pathlib import Path

home = Path(os.environ['TARGET_HOME'])
gm_path = home / '.gemini' / 'GEMINI.md'
gm_path.parent.mkdir(parents=True, exist_ok=True)
start = '<!-- >>> HERDR-CASE3-OUTPUT-LAW >>> -->'
end = '<!-- <<< HERDR-CASE3-OUTPUT-LAW <<< -->'

core_src = (Path(os.environ['SCRIPT_DIR']) / 'GEMINI.md').read_text(encoding='utf-8')
m = re.search(
    r'(<!-- >>> HERDR-CASE3-CORE-RULES >>> -->.*?### B\. Andrej Karpathy Coding Agent Discipline.*?)(?:\n---\n)',
    core_src,
    re.S,
)
if not m:
    raise RuntimeError('Missing HERDR-CASE3 core section in cloudshell/GEMINI.md')
inner = m.group(1).replace('<!-- >>> HERDR-CASE3-CORE-RULES >>> -->', '').strip()
block = f"{start}\n{inner}\n{end}\n"

existing = gm_path.read_text(encoding='utf-8', errors='ignore') if gm_path.exists() else ''
pat = re.compile(re.escape(start) + r'.*?' + re.escape(end) + r'\n?', re.S)
if pat.search(existing):
    updated = pat.sub(block, existing, count=1)
elif existing.strip():
    updated = block.rstrip() + '\n\n' + existing.lstrip()
else:
    updated = block
gm_path.write_text(updated, encoding='utf-8')
PY

# ------------------------------------------------------------------------------
# [2/8] Install Missing Cloud Shell Linux Toolchain (herdr, hc, cbm, rg, jq, agy-auth)
# ------------------------------------------------------------------------------
if [ "$SKIP_TOOLS" -eq 0 ]; then
  echo "--> [2/8] Checking & installing Linux Case 3 binaries (herdr, hc, cbm, rg, jq, agy-auth)..."

  # Preserve existing mcp_config before third-party installers run
  for mc in "$TARGET_HOME/.gemini/config/mcp_config.json" "$TARGET_HOME/.gemini/antigravity/mcp_config.json"; do
    if [ -f "$mc" ]; then
      cp "$mc" "${mc}.bak-pre-setup-$TS"
    fi
  done

  if ! command -v herdr >/dev/null 2>&1; then
    echo "    Installing Herdr TUI & workspace runtime (herdr 0.9.5+)..."
    curl -fsSL https://herdr.dev/install.sh | sh < /dev/null || true
    if ! command -v herdr >/dev/null 2>&1 && [ "$(uname -m)" = "x86_64" ]; then
      curl -fsSL -o "$TARGET_HOME/.local/bin/herdr" https://github.com/herdrdev/herdr/releases/download/v0.9.5/herdr-linux-x86_64 || true
      chmod +x "$TARGET_HOME/.local/bin/herdr" 2>/dev/null || true
    fi
  fi

  if ! command -v hc >/dev/null 2>&1; then
    echo "    Installing optional herdr-core (hc) headless fallback..."
    HC_INSTALL_DIR="$TARGET_HOME/.local/bin" curl -fsSL https://releases.herdr.dev/core/install.sh | sh < /dev/null || true
  fi

  APT_PKGS=""
  command -v rg >/dev/null 2>&1 || APT_PKGS="$APT_PKGS ripgrep"
  command -v jq >/dev/null 2>&1 || APT_PKGS="$APT_PKGS jq"
  if [ -n "$APT_PKGS" ] && command -v apt-get >/dev/null 2>&1; then
    echo "    Installing packages:$APT_PKGS..."
    sudo sh -c "apt-get update -qq && apt-get install -y -qq$APT_PKGS" || true
  fi

  if ! command -v agy >/dev/null 2>&1; then
    echo "    Installing Antigravity CLI (agy)..."
    curl -fsSL https://antigravity.google/cli/install.sh | bash < /dev/null || true
  fi

  if command -v herdr >/dev/null 2>&1 && command -v agy >/dev/null 2>&1; then
    herdr integration install antigravity-cli < /dev/null >/dev/null 2>&1 || true
  fi

  if [ ! -x "$TARGET_HOME/.local/bin/agy-auth" ] && command -v npm >/dev/null 2>&1; then
    echo "    Installing @fikrilal/agy-auth into persistent ~/.local/bin..."
    unset npm_config_tmp 2>/dev/null || true
    TMPDIR="/tmp" npm_config_cache="/tmp/npm-cache" npm_config_prefix="$TARGET_HOME/.local" \
      npm install -g --no-audit --no-fund @fikrilal/agy-auth || true
  fi

  if ! command -v codebase-memory-mcp >/dev/null 2>&1; then
    HOME_FREE_MB="$(df -m "$TARGET_HOME" 2>/dev/null | awk 'NR==2 {print $4}' || echo 2000)"
    echo "    Installing codebase-memory-mcp (free /home=${HOME_FREE_MB}MB)..."
    if [ "$HOME_FREE_MB" -ge 900 ]; then
      curl -fsSL https://raw.githubusercontent.com/DeusData/codebase-memory-mcp/main/install.sh | bash || true
    else
      echo "    WARN: /home free < 900MB; installing CBM into /tmp/cbm-bin with wrapper in ~/.local/bin..."
      mkdir -p /tmp/cbm-bin
      HOME_BAK="$HOME"
      TMP_INSTALL_HOME="/tmp/cbm-install-home"
      mkdir -p "$TMP_INSTALL_HOME/.local/bin"
      chmod 755 /tmp/cbm-bin "$TMP_INSTALL_HOME/.local" "$TMP_INSTALL_HOME/.local/bin" 2>/dev/null || true
      HOME="$TMP_INSTALL_HOME" bash -c 'curl -fsSL https://raw.githubusercontent.com/DeusData/codebase-memory-mcp/main/install.sh | bash' || true
      CBM_FOUND="$(find "$TMP_INSTALL_HOME" -type f -name codebase-memory-mcp | head -n 1 || true)"
      if [ -n "$CBM_FOUND" ]; then
        mv "$CBM_FOUND" /tmp/cbm-bin/codebase-memory-mcp
        chmod +x /tmp/cbm-bin/codebase-memory-mcp
        ln -sfn /tmp/cbm-bin/codebase-memory-mcp "$TARGET_HOME/.local/bin/codebase-memory-mcp"
      fi
      export HOME="$HOME_BAK"
      rm -rf "$TMP_INSTALL_HOME"
    fi
  fi

  BMCP_DIR="$TARGET_HOME/.local/share/browsermcp"
  if [ ! -f "$BMCP_DIR/node_modules/@browsermcp/mcp/dist/index.js" ] && [ -n "$NVM_BIN" ] && [ -x "$NVM_BIN/node" ] && [ -x "$NVM_BIN/npm" ]; then
    HOME_FREE_MB="$(df -m "$TARGET_HOME" 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)"
    if [ "$HOME_FREE_MB" -ge 900 ]; then
      echo "    Installing @browsermcp/mcp@2.5.0 (zero Chromium, free /home=${HOME_FREE_MB}MB)..."
      mkdir -p "$BMCP_DIR"
      unset npm_config_tmp 2>/dev/null || true
      PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 TMPDIR="/tmp" npm_config_cache="/tmp/npm-cache" \
        "$NVM_BIN/npm" --prefix "$BMCP_DIR" install --no-save --no-audit --no-fund @browsermcp/mcp@2.5.0 || true
    else
      echo "    WARN: /home free < 900MB; skipping @browsermcp/mcp install."
    fi
  fi

  if [ ! -x "$TARGET_HOME/.local/bin/agent-browser" ] && [ -n "$NVM_BIN" ] && [ -x "$NVM_BIN/npm" ]; then
    HOME_FREE_MB="$(df -m "$TARGET_HOME" 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)"
    if [ "$HOME_FREE_MB" -ge 900 ]; then
      echo "    Installing vercel-labs/agent-browser into persistent ~/.local/bin (free /home=${HOME_FREE_MB}MB)..."
      unset npm_config_tmp 2>/dev/null || true
      PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 TMPDIR="/tmp" npm_config_cache="/tmp/npm-cache" npm_config_prefix="$TARGET_HOME/.local" \
        "$NVM_BIN/npm" install -g --no-audit --no-fund agent-browser || true
    else
      echo "    WARN: /home free < 900MB; skipping agent-browser install."
    fi
  fi

  # Restore pre-setup mcp_config snapshots before Layer 6 merges cleanly
  for mc in "$TARGET_HOME/.gemini/config/mcp_config.json" "$TARGET_HOME/.gemini/antigravity/mcp_config.json"; do
    if [ -f "${mc}.bak-pre-setup-$TS" ]; then
      mv -f "${mc}.bak-pre-setup-$TS" "$mc"
    fi
  done
else
  echo "--> [2/8] Skipping external binary downloads (--skip-tools)."
fi

# ------------------------------------------------------------------------------
# [3/8] Deploy Herdr Templates, Spinner Daemon & Sidebar Config
# ------------------------------------------------------------------------------
echo "--> [3/8] Deploying Herdr worker/planner templates & sidebar spinner..."
mkdir -p "$TARGET_HOME/.config/herdr-core/templates"
cp "$SCRIPT_DIR/herdr/templates/"*.md "$TARGET_HOME/.config/herdr-core/templates/"

mkdir -p "$TARGET_HOME/.gemini"
cp "$SCRIPT_DIR/herdr/herdr-spinner.py" "$TARGET_HOME/.gemini/herdr-spinner.py"
chmod +x "$TARGET_HOME/.gemini/herdr-spinner.py"

if [ -f "$SCRIPT_DIR/bin/cs-heavy-guard" ]; then
  mkdir -p "$TARGET_HOME/.local/bin"
  cp "$SCRIPT_DIR/bin/cs-heavy-guard" "$TARGET_HOME/.local/bin/cs-heavy-guard"
  chmod +x "$TARGET_HOME/.local/bin/cs-heavy-guard"
  for shim in npm npx jest vitest; do
    ln -sfn "$TARGET_HOME/.local/bin/cs-heavy-guard" "$TARGET_HOME/.local/bin/$shim"
  done
fi

HERDR_CFG="$TARGET_HOME/.config/herdr/config.toml"
HERDR_CFG_BAK="/tmp/herdr-config.toml.bak-$TS"
mkdir -p "$TARGET_HOME/.config/herdr"
[ -f "$HERDR_CFG" ] && cp "$HERDR_CFG" "$HERDR_CFG_BAK"
if python3 - "$HERDR_CFG" <<'PY'
import re, sys
from pathlib import Path

cfg_path = Path(sys.argv[1])
txt = cfg_path.read_text(encoding='utf-8', errors='ignore') if cfg_path.exists() else ''

# Preserve existing $spin customization if user already configured it.
if '$spin' not in txt:
    ui_hdr = re.search(r'(?m)^\[ui\]\s*(?:#.*)?$', txt)
    if not ui_hdr:
        if txt and not txt.endswith('\n'):
            txt += '\n'
        txt += '\n[ui]\nstatus_indicators = "symbols"\n'
    else:
        next_hdr = re.search(r'(?m)^\[[^\]]+\]\s*$', txt[ui_hdr.end():])
        ui_body = txt[ui_hdr.end(): ui_hdr.end() + next_hdr.start()] if next_hdr else txt[ui_hdr.end():]
        if not re.search(r'(?m)^\s*status_indicators\s*=', ui_body):
            insert_at = ui_hdr.end()
            txt = txt[:insert_at] + '\nstatus_indicators = "symbols"' + txt[insert_at:]

    if not re.search(r'(?m)^\[ui\.sidebar\.agents\]\s*(?:#.*)?$', txt):
        if txt and not txt.endswith('\n'):
            txt += '\n'
        txt += (
            '\n# >>> CLOUD-SHELL-VAULT-SPINNER >>>\n'
            '[ui.sidebar.agents]\n'
            'row_gap = 0\n'
            'rows = [["state_icon", "machine", "workspace", "tab"], ["$spin", "agent"]]\n'
            '# <<< CLOUD-SHELL-VAULT-SPINNER <<<\n'
        )
    else:
        print('    WARN: [ui.sidebar.agents] already exists in config.toml; add "$spin" to rows manually if desired.')

try:
    import tomllib
    tomllib.loads(txt)
except ModuleNotFoundError:
    pass
cfg_path.write_text(txt, encoding='utf-8')
PY
then
  if command -v herdr >/dev/null 2>&1 && herdr status 2>/dev/null | grep -q "status: running"; then
    if ! herdr server reload-config >/dev/null 2>&1; then
      echo "    WARN: herdr server reload-config rejected config.toml; restoring backup."
      [ -f "$HERDR_CFG_BAK" ] && cp "$HERDR_CFG_BAK" "$HERDR_CFG"
    else
      python3 "$TARGET_HOME/.gemini/herdr-spinner.py" --stop 2>/dev/null || true
      sleep 0.2
      python3 "$TARGET_HOME/.gemini/herdr-spinner.py" --daemon 2>/dev/null || true
    fi
  fi
else
  echo "    WARN: Failed updating $HERDR_CFG; restoring backup if present."
  [ -f "$HERDR_CFG_BAK" ] && cp "$HERDR_CFG_BAK" "$HERDR_CFG"
fi

# ------------------------------------------------------------------------------
# [4/8] Deploy Skills, CBM Agent Roles & Antigravity CLI Skills
# ------------------------------------------------------------------------------
echo "--> [4/8] Deploying skills, CBM agents, and CLI skills..."
mkdir -p "$TARGET_HOME/.gemini/config/skills"
for skill_dir in "$SCRIPT_DIR/skills/"*; do
  [ -d "$skill_dir" ] || continue
  sname="$(basename "$skill_dir")"
  mkdir -p "$TARGET_HOME/.gemini/config/skills/$sname"
  cp -r "$skill_dir/." "$TARGET_HOME/.gemini/config/skills/$sname/"
done
find "$TARGET_HOME/.gemini/config/skills" -type f \( -name '*.sh' -o -name '*.mjs' -o -name '*.py' \) -exec chmod +x {} +
if [ -d "$TARGET_HOME/.gemini/config/skills/playwright-skill" ]; then
  if [ ! -d "/tmp/pw-skill-deps/node_modules/playwright" ] && [ -n "$NVM_BIN" ] && [ -x "$NVM_BIN/npm" ]; then
    echo "    Pre-warming ephemeral playwright runtime in /tmp/pw-skill-deps (skip browser download)..."
    mkdir -p /tmp/pw-skill-deps
    unset npm_config_tmp 2>/dev/null || true
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 TMPDIR="/tmp" npm_config_cache="/tmp/npm-cache" \
      "$NVM_BIN/npm" --prefix /tmp/pw-skill-deps install --no-save --no-audit --no-fund playwright >/dev/null 2>&1 || true
  fi
  ln -sfn /tmp/pw-skill-deps/node_modules "$TARGET_HOME/.gemini/config/skills/playwright-skill/node_modules" 2>/dev/null || true
fi

mkdir -p "$TARGET_HOME/.agents/skills/codebase-memory"
cp "$SCRIPT_DIR/skills/codebase-memory/SKILL.md" "$TARGET_HOME/.agents/skills/codebase-memory/SKILL.md"

mkdir -p "$TARGET_HOME/.gemini/agents"
cp "$SCRIPT_DIR/agents/"*.md "$TARGET_HOME/.gemini/agents/"

mkdir -p "$TARGET_HOME/.gemini/antigravity-cli/skills"
for cskill_dir in "$SCRIPT_DIR/antigravity-cli-skills/"*; do
  [ -d "$cskill_dir" ] || continue
  cname="$(basename "$cskill_dir")"
  mkdir -p "$TARGET_HOME/.gemini/antigravity-cli/skills/$cname"
  cp -r "$cskill_dir/." "$TARGET_HOME/.gemini/antigravity-cli/skills/$cname/"
done

# ------------------------------------------------------------------------------
# [5/8] Deploy /reload-auth Plugin (~/.gemini/config/plugins/reload-auth/)
# ------------------------------------------------------------------------------
echo "--> [5/8] Deploying /reload-auth plugin..."
mkdir -p "$TARGET_HOME/.gemini/config/plugins/reload-auth/commands"
mkdir -p "$TARGET_HOME/.gemini/config/plugins/reload-auth/skills/reload-auth"
cp -r "$SCRIPT_DIR/plugins/reload-auth/." "$TARGET_HOME/.gemini/config/plugins/reload-auth/"
chmod +x "$TARGET_HOME/.gemini/config/plugins/reload-auth/reload_auth.py"

CONFIG_JSON="$TARGET_HOME/.gemini/config/config.json"
if [ -f "$CONFIG_JSON" ]; then
  python3 -c "
import json, sys
p = sys.argv[1]
try:
    with open(p, 'r') as f: data = json.load(f)
except Exception:
    data = {}
data.setdefault('plugins', {})['reload-auth'] = {'enabled': True}
with open(p, 'w') as f: json.dump(data, f, indent=2)
" "$CONFIG_JSON" 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# [6/8] Deploy Linux Node Lazy MCP Gateway (CBM Only) & Safe Config Merge
# ------------------------------------------------------------------------------
echo "--> [6/8] Deploying Linux lazy-mcp-gateway.js (CBM only)..."
GW_DEST="$TARGET_HOME/.gemini/mcp-gateway"
mkdir -p "$GW_DEST/catalog"
cp "$SCRIPT_DIR/mcp-gateway/lazy-mcp-gateway.js" "$GW_DEST/lazy-mcp-gateway.js"
cp "$SCRIPT_DIR/mcp-gateway/catalog-generator.js" "$GW_DEST/catalog-generator.js"
cp "$SCRIPT_DIR/mcp-gateway/test-gateway.sh" "$GW_DEST/test-gateway.sh"
cp "$SCRIPT_DIR/mcp-gateway/servers.template.json" "$GW_DEST/servers.template.json"
cp "$SCRIPT_DIR/mcp-gateway/mcp_config.template.json" "$GW_DEST/mcp_config.template.json"
cp "$SCRIPT_DIR/mcp-gateway/catalog/codebase-memory-mcp.json" "$GW_DEST/catalog/codebase-memory-mcp.json"
chmod +x "$GW_DEST/lazy-mcp-gateway.js" "$GW_DEST/test-gateway.sh"

CBM_BIN="$(command -v codebase-memory-mcp || echo "$TARGET_HOME/.local/bin/codebase-memory-mcp")"
export TARGET_HOME CBM_BIN SCRIPT_DIR GW_DEST TS NVM_BIN
python3 - <<'PY'
import json, os, shutil
from pathlib import Path

home = Path(os.environ['TARGET_HOME'])
gw_dest = Path(os.environ['GW_DEST'])
kit_gw = Path(os.environ['SCRIPT_DIR']) / 'mcp-gateway'
cbm_bin = os.environ['CBM_BIN']
ts = os.environ['TS']

servers_file = gw_dest / 'servers.json'
tpl_servers = json.loads((kit_gw / 'servers.template.json').read_text(encoding='utf-8'))
tpl_servers['codebase-memory-mcp']['command'] = cbm_bin
cbm_cache_dir = os.environ['CBM_CACHE_DIR']
Path(cbm_cache_dir).mkdir(parents=True, exist_ok=True)
try:
    os.chmod(cbm_cache_dir, 0o700)
except Exception:
    pass
tpl_servers['codebase-memory-mcp'].setdefault('env', {})['CBM_CACHE_DIR'] = cbm_cache_dir
existing_servers = {}
if servers_file.exists():
    shutil.copy2(servers_file, f"{servers_file}.bak-{ts}")
    try:
        existing_servers = json.loads(servers_file.read_text(encoding='utf-8'))
    except Exception:
        existing_servers = {}
existing_servers['codebase-memory-mcp'] = tpl_servers['codebase-memory-mcp']
servers_file.write_text(json.dumps(existing_servers, indent=2) + '\n', encoding='utf-8')

tpl_mcp = json.loads((kit_gw / 'mcp_config.template.json').read_text(encoding='utf-8'))
tpl_mcp['mcpServers']['codebase-memory-mcp']['args'][0] = f"{gw_dest.as_posix()}/lazy-mcp-gateway.js"
targets = [home / '.gemini' / 'config' / 'mcp_config.json']
ide_cfg = home / '.gemini' / 'antigravity' / 'mcp_config.json'
if ide_cfg.exists():
    targets.append(ide_cfg)

for cfg_path in targets:
    cfg_path.parent.mkdir(parents=True, exist_ok=True)
    cfg = {'mcpServers': {}}
    if cfg_path.exists():
        shutil.copy2(cfg_path, f"{cfg_path}.bak-{ts}")
        try:
            cfg = json.loads(cfg_path.read_text())
        except Exception:
            cfg = {'mcpServers': {}}
    servers = cfg.setdefault('mcpServers', {})
    # Upgrade direct eager CBM entries to lazy gateway while leaving all other user servers untouched
    cur_cbm = servers.get('codebase-memory-mcp')
    if not cur_cbm or 'lazy-mcp-gateway' not in json.dumps(cur_cbm):
        servers['codebase-memory-mcp'] = tpl_mcp['mcpServers']['codebase-memory-mcp']

    bmcp_idx = home / '.local' / 'share' / 'browsermcp' / 'node_modules' / '@browsermcp' / 'mcp' / 'dist' / 'index.js'
    nvm_bin = os.environ.get('NVM_BIN', '')
    nvm_node = str(Path(nvm_bin) / 'node') if nvm_bin and (Path(nvm_bin) / 'node').is_file() else (shutil.which('node') or 'node')
    if bmcp_idx.is_file() and 'browsermcp' not in servers:
        servers['browsermcp'] = {
            'command': nvm_node,
            'args': [bmcp_idx.as_posix(), '--port', '9010'],
            'disabled': False,
        }

    cfg_path.write_text(json.dumps(cfg, indent=2) + '\n')
PY

SETTINGS_JSON="$TARGET_HOME/.gemini/settings.json"
if [ -f "$SETTINGS_JSON" ] && grep -q '"codebase-memory-mcp"' "$SETTINGS_JSON" 2>/dev/null; then
  echo "    WARN: ~/.gemini/settings.json contains codebase-memory-mcp; remove eager mcpServers there so lazy gateway handles discovery."
fi

# ------------------------------------------------------------------------------
# [7/8] Login-Safe ~/.profile + ~/.bash_profile & ~/.bashrc Engine + agy-orch
# ------------------------------------------------------------------------------
echo "--> [7/8] Configuring ~/.profile, ~/.bash_profile, ~/.bashrc, and agy-orch..."
ENV_BLOCK_START="# >>> CLOUD-SHELL-VAULT-ENV >>>"
ENV_BLOCK_END="# <<< CLOUD-SHELL-VAULT-ENV <<<"

python3 - <<'PY'
import os, re
from pathlib import Path

home = Path(os.environ['TARGET_HOME'])
env_file = home / '.gemini' / 'cloudshell-env.sh'
env_file.parent.mkdir(parents=True, exist_ok=True)
env_script = r"""# Google Cloud Shell Vault Shared Environment (sourced by ~/.profile and ~/.bashrc)
NVM_BIN="$(ls -d /usr/local/nvm/versions/node/v2*/bin 2>/dev/null | sort -V | tail -n 1 || true)"
# Always force ~/.local/bin then $NVM_BIN ahead of /usr/bin (avoids Node v18 shadowing Node v26)
CLEAN_PATH=""
IFS=':'
for _p in $PATH; do
  [ -n "$_p" ] || continue
  [ "$_p" = "$HOME/.local/bin" ] && continue
  [ -n "$NVM_BIN" ] && [ "$_p" = "$NVM_BIN" ] && continue
  CLEAN_PATH="${CLEAN_PATH:+$CLEAN_PATH:}$_p"
done
unset IFS _p
export PATH="$HOME/.local/bin${NVM_BIN:+:$NVM_BIN}${CLEAN_PATH:+:$CLEAN_PATH}"
unset CLEAN_PATH
export CARGO_TARGET_DIR="/tmp/cargo-target"
export npm_config_cache="/tmp/npm-cache"
unset npm_config_tmp 2>/dev/null || true
export TMPDIR="/tmp"
export YARN_CACHE_FOLDER="/tmp/yarn-cache"
export PIP_NO_CACHE_DIR=1
export PIP_CACHE_DIR="/tmp/pip-cache"
export UV_CACHE_DIR="/tmp/uv-cache"
export PYTHONDONTWRITEBYTECODE=1
export GOCACHE="/tmp/go-build"
export GOMODCACHE="/tmp/go-mod"
export GRADLE_USER_HOME="/tmp/.gradle"
export ANDROID_USER_HOME="/tmp/.android"
export PLAYWRIGHT_BROWSERS_PATH="/tmp/pw-browsers"
export AGENT_BROWSER_SCREENSHOT_FORMAT="jpeg"
export AGENT_BROWSER_SCREENSHOT_QUALITY="80"
export CBM_CACHE_DIR="/tmp/cbm-cache-$(id -u 2>/dev/null || echo user)"
export CBM_MEM_BUDGET_MB="512"
mkdir -p /tmp/cargo-target /tmp/npm-cache /tmp/pip-cache /tmp/go-build /tmp/go-mod /tmp/.gradle "$CBM_CACHE_DIR" 2>/dev/null || true
chmod 700 "$CBM_CACHE_DIR" 2>/dev/null || true
[ -f "$HOME/.config/cloudshell-vault/gh.env" ] && . "$HOME/.config/cloudshell-vault/gh.env"
"""
env_file.write_text(env_script, encoding='utf-8')

env_block = r"""# >>> CLOUD-SHELL-VAULT-ENV >>>
[ -f "$HOME/.gemini/cloudshell-env.sh" ] && . "$HOME/.gemini/cloudshell-env.sh"
# <<< CLOUD-SHELL-VAULT-ENV <<<"""

def upsert(path: Path, start: str, end: str, block: str):
    if path.exists():
        txt = path.read_text(encoding='utf-8', errors='ignore')
        pat = re.compile(re.escape(start) + r".*?" + re.escape(end) + r"\n?", re.S)
        if pat.search(txt):
            txt = pat.sub(block.rstrip() + "\n", txt)
        else:
            txt = txt.rstrip() + "\n\n" + block.rstrip() + "\n"
    else:
        txt = block.rstrip() + "\n"
    path.write_text(txt, encoding='utf-8')

upsert(home / '.profile', '# >>> CLOUD-SHELL-VAULT-ENV >>>', '# <<< CLOUD-SHELL-VAULT-ENV <<<', env_block)

# Ensure Debian/Ubuntu ~/.bash_profile or ~/.bash_login sources ~/.profile when present
for bp_name in ('.bash_profile', '.bash_login'):
    bp = home / bp_name
    if bp.exists():
        btxt = bp.read_text(encoding='utf-8', errors='ignore')
        if '.profile' not in btxt:
            bp.write_text(btxt.rstrip() + '\n\n# Added by cloud-shell-vault so hc login shells keep NVM and CBM exports\n[ -f "$HOME/.profile" ] && . "$HOME/.profile"\n', encoding='utf-8')

# Source cloudshell-env.sh directly (never ~/.profile) so Debian ~/.profile -> ~/.bashrc never recurses
rc_block = r"""# >>> CLOUD-SHELL-VAULT-SHELL >>>
[ -f "$HOME/.gemini/cloudshell-env.sh" ] && . "$HOME/.gemini/cloudshell-env.sh"
alias diskprobe="$HOME/.gemini/config/skills/zero-bloat-cloud/scripts/disk_probe.sh"
alias resprobe="$HOME/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh"
alias diskpurge="$HOME/.gemini/config/skills/zero-bloat-cloud/scripts/emergency_purge.sh"
alias cs-doctor="bash $HOME/cloud-shell-vault/cloudshell/doctor.sh"
alias agy="agy --dangerously-skip-permissions"

agy-spinner() {
  case "${1:-status}" in
    start) python3 "$HOME/.gemini/herdr-spinner.py" --daemon ;;
    stop)  python3 "$HOME/.gemini/herdr-spinner.py" --stop ;;
    status)
      if pgrep -f "herdr-spinner.py" >/dev/null 2>&1; then
        echo "herdr-spinner ACTIVE"
      else
        echo "herdr-spinner OFF"
      fi
      ;;
    *) echo "Usage: agy-spinner [start|stop|status]" ;;
  esac
}

# Launch main agy inside Herdr TUI when HERDR_ENV=1; otherwise open herdr TUI (or HC_HEADLESS=1 for hc attach fallback)
agy-orch() {
  if [ "${HERDR_ENV:-}" = "1" ]; then
    python3 "$HOME/.gemini/herdr-spinner.py" --daemon 2>/dev/null || true
    agy "$@"
  elif [ "${HC_HEADLESS:-0}" != "1" ] && command -v herdr >/dev/null 2>&1; then
    echo "==> Opening Herdr TUI (type 'agy' inside its workspace pane so spawned workers appear in tabs & bottom-left Agents sidebar; pass HC_HEADLESS=1 agy-orch for headless hc)."
    herdr
  elif command -v hc >/dev/null 2>&1; then
    _AGY_ORCH_SEQ=$(( ${_AGY_ORCH_SEQ:-0} + 1 ))
    local name="orch-$$-${_AGY_ORCH_SEQ}"
    if hc run --bg --name "$name" --cwd "$(pwd)" agy --dangerously-skip-permissions "$@"; then
      hc attach "$name"
    else
      agy "$@"
    fi
  else
    agy "$@"
  fi
}

# Google Cloud Shell Keep-Alive Engine (strictly OFF by default)
workmode() {
  if pgrep -f "cs-heartbeat" >/dev/null 2>&1; then
    echo "Work Mode already active."
    return 0
  fi
  echo "Work Mode Activated: terminal keep-alive every 25s (run workmode-off when finished)."
  (exec -a cs-heartbeat bash -c '
    while true; do
      printf "\033]0;[Work Mode Active] %s\007" "$(date +%H:%M:%S)" > /dev/tty 2>/dev/null || true
      sleep 25
    done
  ' &)
}
alias workmode-off='pkill -f cs-heartbeat 2>/dev/null && echo "Work Mode deactivated. VM will sleep after 20m idle."'
alias workmode-status='pgrep -f "cs-heartbeat" >/dev/null 2>&1 && echo "Work Mode ACTIVE" || echo "Work Mode OFF"'
# <<< CLOUD-SHELL-VAULT-SHELL <<<"""

rc_path = home / '.bashrc'
if rc_path.exists():
    rc_txt = rc_path.read_text(encoding='utf-8', errors='ignore')
    legacy_pat = re.compile(r"# ==============================================================================\n# 🛡️ 0\.01% Zero-Disk-Bloat Ephemeral Redirection Engine.*?alias workmode-status=.*?\n", re.S)
    rc_txt = legacy_pat.sub("", rc_txt)
    rc_txt = re.sub(r'(?m)^alias agy=.*\n?', '', rc_txt)
    rc_path.write_text(rc_txt, encoding='utf-8')
upsert(rc_path, '# >>> CLOUD-SHELL-VAULT-SHELL >>>', '# <<< CLOUD-SHELL-VAULT-SHELL <<<', rc_block)

# Also inject global browser-playbooks directive into ~/.gemini/GEMINI.md without disturbing CBM or other global rules
vault_gemini = Path(os.environ['SCRIPT_DIR']) / 'GEMINI.md'
if vault_gemini.exists():
    bp_m = re.search(r'<!-- browser-playbooks:start -->.*?<!-- browser-playbooks:end -->', vault_gemini.read_text(encoding='utf-8'), re.S)
    if bp_m:
        (home / '.gemini').mkdir(parents=True, exist_ok=True)
        upsert(home / '.gemini' / 'GEMINI.md', '<!-- browser-playbooks:start -->', '<!-- browser-playbooks:end -->', bp_m.group(0))
PY

pkill -f cs-heartbeat 2>/dev/null || true

# Optional Project Workspace Injection
if [ -n "$PROJECT_TARGET" ] && [ -d "$PROJECT_TARGET" ]; then
  echo "--> [Project] Injecting rules into $PROJECT_TARGET..."
  cp "$SCRIPT_DIR/GEMINI.md" "$PROJECT_TARGET/GEMINI.md"
  mkdir -p "$PROJECT_TARGET/.agents/rules"
  cp "$SCRIPT_DIR/rules/GEMINI.md" "$PROJECT_TARGET/.agents/rules/build_policy.md"
fi

# ------------------------------------------------------------------------------
# [8/8] Parity Doctor & Live Resource Probe
# ------------------------------------------------------------------------------
echo "--> [8/8] Running Cloud Shell Parity Doctor..."
bash "$SCRIPT_DIR/doctor.sh"
