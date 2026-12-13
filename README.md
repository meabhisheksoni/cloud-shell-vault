# 🛡️ Google Cloud Shell Native Terminal Vault

> A battle-tested, anti-fragile repository providing a **two-sided architecture** for Google Cloud Shell:
> 1. **Remote Cloud Shell Side (`cloudshell/`):** Autonomous 1-click Antigravity & Gemini CLI setup, 4.8 GB storage conservation (redirecting compiler caches to `/tmp`), multi-terminal authentication rotation (`/reload-auth`), and instance identity probing.
> 2. **Local Windows PC Side (`local-pc/`):** Native OpenSSH integration, dynamic 1-word shortcuts (`csshdev1`, `csshwork`, `cssh personal`), automated OAuth authentication, and keep-alive configuration for PowerShell 7 and Windows PowerShell 5.1.

---

## 🗂️ Clean Repository Architecture

```text
cloud-shell-vault/
├── cloudshell/                            # ☁️ REMOTE GOOGLE CLOUD SHELL ENVIRONMENT
│   ├── probe.sh                           # Connection probe (outputs email, project, user & linking commands)
│   ├── setup.sh                           # 1-click autonomous 8-layer deployment (Herdr, CBM, skills & rules)
│   ├── doctor.sh                          # POSIX health check & parity doctor (`--deep` / `--non-strict`)
│   ├── GEMINI.md                          # Antigravity master directives, Potato/Karpathy rules & zero-bloat
│   ├── rules/                             # Permanent global build policies synced to build_policy.md
│   ├── herdr/                             # `templates/` (`agy-worker/planner`) + `herdr-spinner.py` (`$spin` daemon)
│   ├── bin/                               # `cs-heavy-guard` PATH shims (`npm`/`npx`/`jest`/`vitest`)
│   ├── agents/                            # `codebase-memory` subagent definitions
│   ├── mcp-gateway/                       # Linux `-pgid`-safe Node `lazy-mcp-gateway.js` (CBM only) + smoke test
│   ├── skills/                            # Zero-bloat, Android, Herdr Case 3, CBM, 3D motion, web-craft, UI, Stitch & GCP skills
│   │   ├── herdr-orchestrator/            # Visual Cloud Shell `herdr` 0.9.5 tabs + `hc` fallback orchestration
│   │   ├── codebase-memory/               # CBM structural graph lookup guide (`CBM_CACHE_DIR=/tmp/cbm-cache`)
│   │   ├── zero-bloat-cloud/              # Ephemeral /tmp build cache redirection & `resource_probe.sh`
│   │   └── cloud-android-deploy/          # 4-Layer Hybrid RN/Android zero-tap phone deploy & `cloud_verify.sh`
│   ├── antigravity-cli-skills/            # `auto-hardened-plan` & `multi-phase-audit` pipelines
│   ├── plugins/                           # /reload-auth plugin for multi-terminal account switching
│   ├── CLOUD_SHELL_HERDR_GUIDE.md         # Operational guide for `herdr` tabs/agents sidebar + `hc` fallback & uncapped workers
│   ├── ANTI_FRAGILE_CLOUD_SHELL_SOP.md    # Forensic post-mortem & AI agent guidelines
│   ├── ZERO_BLOAT_CLOUD_SHELL_GUIDE.md    # 4.8 GB storage conservation guide
│   ├── THE_0.01_PERCENT_ENGINEER_PLAYBOOK.md # Remote CI & kernel execution playbook
│   └── CLOUD_SHELL_SSH_GUIDE.md           # Operational reference guide
│
├── local-pc/                              # 💻 LOCAL WINDOWS PC CLIENT
│   ├── cloudshell-ssh.ps1                 # Master PowerShell SSH engine, alias manager & shortcut creator
│   ├── cloudshell-proxy.py                # Binary-safe OpenSSH ProxyCommand WebSocket bridge (herdr-app / IDE Remote-SSH)
│   └── Link-CloudShell.bat                # 1-Click double-clickable linker for non-tech users
│
├── Link-CloudShell.bat                    # 🖱️ Root 1-click double-clickable shortcut linker
├── LOCAL_PC_SSH_SETUP.md                  # 📖 Comprehensive Local PC SSH setup & shortcut guide
├── setup.sh                               # Root forwarding shim to cloudshell/setup.sh
└── README.md                              # Main documentation hub
```

---

## ⚡ Quickstart: Both Sides in Under 2 Minutes

### Part 1: Remote Cloud Shell (Run in Browser Terminal)

1. **Deploy all Antigravity skills, zero-bloat redirection & rules:**
   ```bash
   git clone https://github.com/meabhisheksoni/cloud-shell-vault.git && ./cloud-shell-vault/setup.sh
   ```

2. **Probe connection details for linking to your PC:**
   ```bash
   ./cloud-shell-vault/cloudshell/probe.sh
   ```
   *(Outputs the account email, project ID, linux user, and hostname. Copy the entire block).*

---

### Part 2: Local Windows PC (Double-Click Setup)

1. **Double-click `Link-CloudShell.bat` on your PC:**
   - A command window opens automatically.
   - Paste the copied block (or allow clipboard auto-detection).
   - Enter your chosen shortcut name (e.g. `dev1` or `work`).
   - Setup done!

2. **Connect anytime in 1 word:**
   ```powershell
   csshdev1
   ```
   *(Or: `cssh dev1`).*

On first launch, Google OAuth will open in your default browser. Click **Allow** once, and your terminal will connect natively straight into `username@cloudshell:~$` with zero PuTTY popups, active keep-alive, and automatic loopback forwarding (`ADB :5037`, `Metro :8081`, `Receiver :18999`, `BrowserMCP -L :9010`, and `Chrome CDP -R :9222` via `csshdev1 -ChromeDebug` for driving local Windows Chrome cleanly from Cloud Shell `agent-browser` / `playwright-skill`). For Android/Kotlin GitHub Actions offloading across multiple Cloud Shells, double-click `Link-CloudShell.bat` and select option `[2]` (`Set-CloudShellGitHubAuth`) once to store a DPAPI-encrypted token on your PC and sync it silently into every Cloud Shell without ever committing secrets to git.

---

## 📁 Detailed Guide Reference

| Guide | Target Platform | Description |
| :--- | :--- | :--- |
| **[`LOCAL_PC_SSH_SETUP.md`](LOCAL_PC_SSH_SETUP.md)** | **Local Windows PC** | Step-by-step instructions for managing shortcuts (`csshdev1`, `csshwork`), OAuth browser logins, and keep-alive configuration. |
| **[`cloudshell/ANTI_FRAGILE_CLOUD_SHELL_SOP.md`](cloudshell/ANTI_FRAGILE_CLOUD_SHELL_SOP.md)** | **AI Agents & Engineers** | Forensic failure post-mortems, strict AI prohibitions, and Windows OpenSSH golden code patterns. |
| **[`cloudshell/ZERO_BLOAT_CLOUD_SHELL_GUIDE.md`](cloudshell/ZERO_BLOAT_CLOUD_SHELL_GUIDE.md)** | **Cloud Shell** | Ephemeral `/tmp` redirection across Rust, Node, Python, Go, and Gradle to avoid filling the 4.8 GB home disk. |
| **[`cloudshell/THE_0.01_PERCENT_ENGINEER_PLAYBOOK.md`](cloudshell/THE_0.01_PERCENT_ENGINEER_PLAYBOOK.md)** | **Developers & AI Agents** | Architectural playbook covering CI offloading, OS kernel insights, and cloud execution optimization. |
| **[`cloudshell/CLOUD_SHELL_HERDR_GUIDE.md`](cloudshell/CLOUD_SHELL_HERDR_GUIDE.md)** | **Cloud Shell Orchestration** | Running visual `herdr` (`0.9.5+` tabs & bottom-left `agents` sidebar) with `hc` fallback, adaptive workers, and `CBM` `/tmp` cache. |
| **[`cloudshell/skills/cloud-android-deploy/SKILL.md`](cloudshell/skills/cloud-android-deploy/SKILL.md)** | **Cloud Shell + Phone** | 4-Layer Hybrid RN/Android build router (Metro `/tmp`, 4-core Codespaces, GitHub Actions) + zero-tap dual SSH tunnel (`-R 5037`, `-L 8081`). |
| **[`cloudshell/skills/cloud-android-deploy/references/CODESPACES_VS_ACTIONS_AUDIT.md`](cloudshell/skills/cloud-android-deploy/references/CODESPACES_VS_ACTIONS_AUDIT.md)** | **Architects** | Anti-fragile quantitative audit comparing Only-Codespaces vs Only-Actions vs 4-Layer Hybrid (`15 GB-month` math & `2 vCPU` private runner reality). |
| **[`cloudshell/skills/cloud-android-deploy/references/FRESH_CLOUD_SHELL_GUIDE.md`](cloudshell/skills/cloud-android-deploy/references/FRESH_CLOUD_SHELL_GUIDE.md)** | **Fresh PC / Cloud Shell** | Step-by-step zero-friction setup for a brand-new Windows/Linux PC + fresh Cloud Shell (`csshphone` auto-bridge across all aliases & OEM USB toggles). |

---

## ⏱️ Quota & Disconnect Rules

1. **Weekly Quota:** Google Cloud Shell provides **50 active hours per rolling 7 days** at $0 cost.
2. **Clean Disconnect:** Type `exit` inside the terminal to close the connection.
3. **Quota Freezing:** After disconnecting, Google's idle watchdog turns off the container VM after **20 minutes of inactivity**, freezing quota consumption while keeping your 5 GB `$HOME` disk safe.

---

## 📄 License
MIT License. Maintained for personal automation and cross-agent reproducibility.
