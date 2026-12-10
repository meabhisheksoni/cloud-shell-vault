# Fresh PC & Fresh Google Cloud Shell — Zero-Tap Android Setup Guide

Use this guide whenever you open a **brand-new Google Cloud Shell account** or set up a **fresh Windows / Linux PC** with a physical Android phone.

---

## Step 1: Fresh Google Cloud Shell Setup (1 Command — 100% Automated)

Inside the fresh Google Cloud Shell browser terminal, run:
```bash
git clone https://github.com/meabhisheksoni/cloud-shell-vault.git && ./cloud-shell-vault/setup.sh
```
This automatically installs:
- `~/GEMINI.md` & `~/.gemini/config/rules/build_policy.md` (Global Cloud Shell + Android Zero-Tap rules)
- `~/.gemini/config/skills/zero-bloat-cloud/` & `~/.gemini/config/skills/cloud-android-deploy/`
- `/reload-auth` plugin + `/tmp` compiler redirections in `~/.bashrc`

*(Optional for Hybrid Codespaces builds)*: Refresh `gh` with `codespace` scope once:
```bash
gh auth refresh -h github.com -s codespace
```

---

## Step 2: Fresh Phone One-Time Setup (~90 Seconds)

1. `Settings → About phone → Tap Build Number 7 times` → unlocks **Developer options**.
2. Inside **Developer options**:
   - **USB debugging** → `ON`
   - **Verify apps over USB** → `OFF`
3. **OEM Anti-Popup Toggles (Required on Xiaomi / Redmi / POCO / Oppo / Realme / Vivo):**
   - **Install via USB** → `ON`
   - **USB debugging (Security settings)** → `ON`
   - **Disable permission monitoring** (Oppo/Realme) → `ON`
4. Plug phone into your local PC via USB and tap **"Always allow from this computer"**.

---

## Step 3: Fresh Local Windows PC Setup (Only `~15 MB` `adb` + `gcloud` CLI — No Android Studio!)

### 3A. Install `adb` (`platform-tools`) on Windows PowerShell (Skip if `adb devices` already works)
```powershell
Invoke-WebRequest "https://dl.google.com/android/repository/platform-tools-latest-windows.zip" -OutFile "$env:TEMP\pt.zip"
Expand-Archive "$env:TEMP\pt.zip" -DestinationPath "$env:LOCALAPPDATA" -Force
Remove-Item "$env:TEMP\pt.zip"
$env:Path += ";$env:LOCALAPPDATA\platform-tools"
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path","User") + ";$env:LOCALAPPDATA\platform-tools", "User")
adb devices
```

### 3B. Verify Cloud Shell Email & Launch Dual Tunnel (1 Line)
1. Inside Cloud Shell, check your exact active Google email:
   ```bash
   gcloud config get-value account
   ```
2. On **Windows PowerShell**, log into that exact same email once if it isn't in `gcloud auth list`:
   ```powershell
   gcloud auth list
   # If missing: gcloud auth login
   ```
3. Run the dual-port bridge (forwards ADB `:5037` to Cloud Shell AND Metro `:8081` back to Windows for `adb reverse`):
   ```powershell
   adb start-server; gcloud cloud-shell ssh --account=<CLOUD_SHELL_EMAIL> --command="sleep 3600" --ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null" --ssh-flag="-R" --ssh-flag="127.0.0.1:5037:127.0.0.1:5037" --ssh-flag="-L" --ssh-flag="127.0.0.1:8081:127.0.0.1:8081"
   ```
   *(If PuTTY asks `Store key in cache? (y/n)`, type `y` and press Enter.)*

### 3C. Universal Multi-Account Shortcuts (`cssh` + `csshphone` via `cloudshell-ssh.ps1`)
Update your local Windows `cloudshell-ssh.ps1` once from Cloud Shell (syncs latest `local-pc/cloudshell-ssh.ps1` cleanly into Windows PowerShell):
```powershell
gcloud cloud-shell scp --account=<CLOUD_SHELL_EMAIL> cloudshell:~/cloud-shell-vault/local-pc/cloudshell-ssh.ps1 "$HOME\.cloudshell\cloudshell-ssh.ps1"; . $PROFILE; cssh -List
```
*(Or via `gh` if logged in on Windows: `gh api repos/meabhisheksoni/cloud-shell-vault/contents/local-pc/cloudshell-ssh.ps1 -H "Accept: application/vnd.github.raw" | Set-Content "$HOME\.cloudshell\cloudshell-ssh.ps1" -Encoding UTF8; . $PROFILE; cssh -List`.)*
Once updated, **every** alias in `cssh -List` (`csshwork`, `csshpersonal`, `csshdev1`, and any future alias) automatically detects your USB phone via `adb`, forwards `127.0.0.1:5037` (and `127.0.0.1:8081` if free on Windows), and registers `csshphone<alias>`:
- **All-in-one terminal + phone bridge:** `csshwork` (or `csshphone work`, `csshpersonal`, `csshdev1`; auto-remaps `8082..8090` if `8081` is taken)
- **Kotlin / non-Metro session (leaves `8081` free):** `cssh dev1 -NoMetro`
- **Browser Cloud Shell background bridge:** `csshphone work -TunnelOnly`
- **Provision vault on another Cloud Shell account in 1 command:** `cssh personal -SetupVault`
- **Skip phone forwarding if needed:** `cssh work -NoPhone`

---

## Step 4: Linux / macOS Local PC Equivalent
```bash
adb start-server && \
gcloud cloud-shell ssh --account=<CLOUD_SHELL_EMAIL> --command="sleep 3600" \
  --ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null" \
  --ssh-flag="-R" --ssh-flag="127.0.0.1:5037:127.0.0.1:5037" \
  --ssh-flag="-L" --ssh-flag="127.0.0.1:8081:127.0.0.1:8081"
```

---

## Step 5: What the User Does vs. What Antigravity Automates

| Phase | User Action (Minimal) | Antigravity Agent Action (Autonomous) |
|:---|:---|:---|
| **Fresh Cloud Shell** | Run 1-line `cloud-shell-vault/setup.sh` | Configures `GEMINI.md`, global rules, skills, `/tmp` redirects |
| **Local PC Bridge** | Plug USB phone + run `cssh<alias>` (or `-NoMetro` for Kotlin) | Guards `:5037`, checks `adb devices`, preserves `adb reverse` fallback ports |
| **JS / UI Edits (RN)** | Watch phone screen | Runs `/tmp` Metro watcher → **1–2s Fast Refresh** |
| **Native APK Build** | None | Picks **4-core Codespace** (sprints + immediate `stop`) or **GitHub Actions CI**, fetches `.apk` to `/tmp` |
| **Install & Launch** | **Zero clicks / Zero taps** | `adb install -r -d -g` + `am force-stop` + `am start` + `pidof` / `logcat` verification |
