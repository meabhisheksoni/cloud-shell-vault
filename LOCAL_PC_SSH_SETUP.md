# 🖥️ Google Cloud Shell to Local PC (Native SSH Setup Guide)

This guide documents the native OpenSSH integration for connecting any Google Cloud Shell instance to your local Windows PC (PowerShell 7 & Windows PowerShell 5.1).

---

## 🎯 What This Solves

Connecting to Google Cloud Shell traditionally suffered from:
- Legacy PuTTY GUI popups.
- Idle timeouts disconnecting sessions after 5 to 10 minutes.
- Complex multi-account management when switching between multiple Google Cloud Shell instances.
- Tedious field-by-field manual copying of connection parameters.

This system provides:
- **Zero PuTTY popups:** Native `ssh.exe` integration inside Windows Terminal.
- **1-Click double-clickable setup:** Double-click `Link-CloudShell.bat` to launch an interactive setup console.
- **Bulk multi-line paste:** Copy the full probe block from Cloud Shell and paste it all at once.
- **Custom random shortcuts:** Name your shortcut anything (`csshdev1`, `csshpersonal`, `csshwork`, `csshclient`).
- **Automated OAuth:** Opens browser authentication automatically on first connection and stores credentials permanently.
- **Anti-Drop keep-alive:** Maintains active WebSocket tunnel with 15-second client keep-alive pings.
- **Quota preservation:** Typing `exit` cleanly disconnects, allowing Google Cloud Shell to terminate after 20 minutes to freeze your 50-hour weekly quota.

---

## ⚡ The 2-Step Non-Tech Workflow (Double-Click Setup)

### Step 1: Double-Click `Link-CloudShell.bat` on Your PC
1. On your Windows PC, double-click **`Link-CloudShell.bat`** (on your Desktop, at repo root, or inside `local-pc/`).
2. The linker window prints a 1-line command at the top. Run it inside any Google Cloud Shell terminal in your browser (or run `./cloudshell/probe.sh`):
```bash
printf 'Email Account: %s\nProject ID:    %s\nLinux User:    %s\nHostname:      %s\n' "$(gcloud config get-value account 2>/dev/null)" "$(gcloud config get-value project 2>/dev/null)" "$(whoami)" "$(hostname)"
```
**Select and copy the output block** (`Ctrl + C`), or paste it directly into the linker prompt and press **Enter** on an empty line.

---

### Step 2: Authenticate & Name Your Shortcut
1. If probe details are already on your clipboard, confirm `Use these clipboard details? [Y/n]`.
2. When prompted, type your chosen shortcut name (e.g. `dev1` or `work`, with or without `cssh`):
   ```text
   Enter shortcut name: dev1
   ```
3. The tool extracts the Email Account, Project ID, Linux User, and Hostname, saves them to `$HOME\.cloudshell-aliases.json`, opens `gcloud auth login` in your browser if needed, and optionally offers `csshdev1 -SetupVault` (`[Y/n]`).
4. **Setup done!** Open a new PowerShell window (or run `. $PROFILE`) to use your new `csshdev1` command.

---

### Step 3: Connect Anytime in 1 Command
Open PowerShell or Windows Terminal and type your shortcut:
```powershell
csshdev1
# or
cssh dev1
```
On first launch, your browser will open once for Google OAuth approval. Approve it, and your session attaches directly into the Cloud Shell terminal.

---

## 🛠️ Shortcut Management Commands

| Action | PowerShell Command |
| :--- | :--- |
| **Double-click linker** | Double-click `Link-CloudShell.bat` |
| **List all shortcuts** | `cssh -List` or `Get-CloudShellAlias` |
| **Add shortcut interactively** | `Add-CloudShellAlias` (launches interactive paste wizard) |
| **Add shortcut via CLI** | `Add-CloudShellAlias -Alias dev1 -Email user@example.com` |
| **Remove a shortcut** | `Remove-CloudShellAlias -Alias dev1` |
| **Connect via shortcut** | `csshdev1` or `cssh dev1` *(auto-bridges USB phone ADB `:5037`, Metro `:8081` with `8082..8090` fallback, Receiver `:18999`, BrowserMCP `:9010`, and Chrome CDP `-R :9222`)* |
| **Launch Chrome Debug + CDP** | `csshdev1 -ChromeDebug` *(launches isolated Windows Chrome on `127.0.0.1:9222` for Cloud Shell `agent-browser --cdp 9222` / `playwright-skill`)* |
| **Kotlin / non-Metro tab** | `cssh dev1 -NoMetro` *(keeps `:5037` ADB bridge while leaving `:8081` free for RN sessions)* |
| **Skip BrowserMCP / CDP bridges** | `cssh dev1 -NoBrowser` / `cssh dev1 -NoCdp` *(or override `-BrowserPort 9011` / `-CdpPort 9223`)* |
| **Force phone bridge** | `csshphonedev1` or `csshphone dev1` *(`-TunnelOnly` for browser Cloud Shell)* |
| **Skip phone ports** | `cssh dev1 -NoPhone` |
| **Provision vault remotely** | `cssh dev1 -SetupVault` *(installs `cloud-shell-vault` + skills and auto-syncs saved 1-time GitHub token)* |
| **1-time GitHub auto-auth (PC)** | `Set-CloudShellGitHubAuth` or double-click `Link-CloudShell.bat` option `[2]` *(DPAPI-encrypted locally; zero repeated `gh auth login`)* |
| **Sync GitHub auth to shell** | `cssh dev1 -SyncGitHub` *(pushes saved 1-time GitHub token into `dev1` CLI/git without committing secrets to git)* |
| **Pre-warm Cloud Shell VM** | `csshdev1 -Wake` *(boots stopped Cloud Shell VM & pushes `~/.ssh/google_compute_engine` before clicking Add in `herdr-app`)* |
| **Sync `~/.ssh/cloudshell_hosts.conf`** | `cssh -SyncSshConfig` *(regenerates BOM-free OpenSSH `ProxyCommand` stanzas for `herdr-app`, VS Code & Cursor)* |
| **Direct email connect** | `cssh user@example.com` |

---

## 📁 Where Aliases are Stored

All shortcuts and metadata are persisted in:
```text
C:\Users\<YourUsername>\.cloudshell-aliases.json
```

Format:
```json
{
  "aliases": {
    "work": {
      "email": "work@example.com",
      "projectId": "",
      "linuxUser": "",
      "hostname": ""
    },
    "dev1": {
      "email": "dev1@example.com",
      "projectId": "proj-cloud-dev1",
      "linuxUser": "user_dev1",
      "hostname": "cs-instance-dev1",
      "addedAt": "2026-10-30 05:06:43"
    }
  }
}
```

---

## ⏱️ Disconnect & Freezing Weekly Quota

- Google Cloud Shell includes a **50-hour weekly quota**.
- To disconnect cleanly, type `exit` in the terminal.
- Disconnecting closes the local tunnel.
- Google's backend detects idle state and terminates the VM after 20 minutes, freezing quota usage.
- All persistent storage in `$HOME` (up to 5 GB) remains intact across sessions.

---

## 🖥️ Connecting from `herdr-app` Desktop (`Settings -> Machines -> Add a machine`)

`cloudshell-ssh.ps1` automatically bundles `local-pc/cloudshell-proxy.py` and writes BOM-free OpenSSH host entries into `%USERPROFILE%\.ssh\cloudshell_hosts.conf` (`included at the top of ~/.ssh/config` above `Host *` with `ClearAllForwardings yes`).

1. If your target Cloud Shell VM is stopped, pre-warm it first (since `hc.exe` enforces a `20 s` handshake timeout while cold Cloud Shell VMs boot in `25–50 s`):
   ```powershell
   csshdev1 -Wake
   ```
2. Open **`herdr-app`** -> **Settings** -> **Machines** -> **Add a machine**.
3. Under **From your ssh config**, click **Add** next to `csshdev1` (`or ssh csshdev1` / VS Code Remote-SSH / Cursor).
4. **Quota & Phone Bridge Note:** While `csshdev1` stays connected inside `herdr-app`, keep-alive pings prevent Cloud Shell idle shutdown (`consuming 50h/week quota`); remove (`hc machine rm csshdev1`) or close `herdr-app` when idle. Keep USB ADB (`:5037`) running via `csshdev1` or `csshphonedev1 -TunnelOnly` whenever deploying APKs to your phone.

---

## 🌐 Controlling Local Chrome from Cloud Shell (`Browser MCP :9010`)

`csshdev1` automatically forwards loopback port `9010` (`-L 127.0.0.1:9010:127.0.0.1:9010`) alongside your phone ADB bridge (`zero extra gcloud command needed`), and `setup.sh` installs zero-Chromium `@browsermcp/mcp@2.5.0` (`~44 MB`) into `~/.local/share/browsermcp`.

1. Connect via `csshdev1` (or `csshdev1 -TunnelOnly` in a background PowerShell tab when working from `herdr-app`).
2. Keep Chrome open on Windows with the **Browser MCP** extension (`bjfgambnhccakkhmkepdoekmckoijdlc`, Relay port `9010`).
3. Open a **fresh `agy` session** on Cloud Shell, run a `browser` tool prompt, match the 6-digit code printed by `agy`, and click **Allow** once in the extension popup (`saved permanently across restarts`).

### Controlling Live Windows Chrome via `agent-browser --cdp 9222` & `playwright-skill`

`csshdev1` automatically creates a reverse tunnel (`-R 127.0.0.1:9222:127.0.0.1:9222`) from Cloud Shell back to your PC (`no manual gcloud ssh command needed`).

1. Run **`csshdev1 -ChromeDebug`** (`or csshdev1 -ChromeDebug -TunnelOnly` if running `agy` inside `herdr-app`) to launch an isolated Windows Chrome debug profile on `127.0.0.1:9222` (`your personal Chrome tabs remain untouched`).
2. Inside Cloud Shell, verify `curl -fsS http://127.0.0.1:9222/json/version` and drive your PC Chrome via `agent-browser --cdp 9222 ...` or `playwright-skill` (`chromium.connectOverCDP('http://127.0.0.1:9222')`).
