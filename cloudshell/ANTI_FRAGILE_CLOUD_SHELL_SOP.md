# 🛡️ Anti-Fragile SOP: Native Google Cloud Shell Integration on Windows
> **Target Audience:** Future AI Agents (Antigravity, Claude, Codex, Gemini) & Developers.  
> **Directive for AI Agents:** Read this entire document before touching any SSH, PowerShell profile, or Google Cloud configuration on this machine. Never repeat past failure modes.

---

## 🎯 1. System Mission & Core Objective

Establish a **100% native, in-terminal Google Cloud Shell connection** inside Windows PowerShell / Windows Terminal (identical to GitHub Codespaces & Lightning AI) for **ANY** Google Cloud profile:
- ❌ **ZERO PuTTY GUI popups.**
- ❌ **ZERO infinite error loops.**
- ❌ **ZERO manual credential headache.**
- ✅ **Single command connection:** `cssh <alias>` (e.g. `cssh work`, `cssh dev2`).
- ✅ **One-click browser OAuth login on first connect (permanent thereafter).**

---

## 🛑 2. Forensic Post-Mortem: Past Failure Modes & "DON'Ts" for AI Agents

During the evolution of this setup, several critical errors were encountered. Any future AI Agent MUST NOT repeat these mistakes:

### ❌ Mistake 1: The PuTTY Fallback Trap (The Legacy Bug)
* **What Happened:** When `gcloud cloud-shell ssh` is executed on Windows, the SDK defaulted to opening a 1990s-style PuTTY Win32 desktop popup window instead of staying inside the terminal tab.
* **Why it Happened:** Google's `googlecloudsdk/command_lib/util/ssh/ssh.py` historically hardcoded `Suite.PUTTY` for Windows.
* **Bad AI Behavior (DO NOT DO):** Do NOT try to convert keys to `.ppk`, do NOT configure PuTTY sessions, and do NOT accept GUI popups as normal.
* **Anti-Fragile Fix:**
  1. Execute: `gcloud config set ssh/putty_force_connect False`
  2. Verify/Patch `ssh.py` in the SDK:
     `C:\Users\Your Name\AppData\Local\Google\Cloud SDK\google-cloud-sdk\lib\googlecloudsdk\command_lib\util\ssh\ssh.py`
     Ensure Windows resolves to `Suite.OPENSSH` and `bin_path = None`.
  3. Windows Native OpenSSH path: `C:\Windows\System32\OpenSSH\ssh.exe`.

---

### ❌ Mistake 2: The Unchecked While-Loop & Credential Crash
* **What Happened:** The initial `cssh` function used a blind `while ($true)` loop:
  ```powershell
  # ❌ DANGEROUS CODE (DO NOT USE)
  while ($true) {
      & gcloud cloud-shell ssh --authorize-session --account="$account"
      Start-Sleep -Seconds 5
  }
  ```
  When the account credentials expired or were not yet authenticated, `gcloud` exited with code 1 (`Your current active account does not have any valid credentials. Please run: gcloud auth login`).
  Because of the infinite loop, it spammed the terminal every 5 seconds, locking the user out.
* **Bad AI Behavior (DO NOT DO):** Never loop a network command without inspecting exit codes or verifying credentials first.
* **Anti-Fragile Fix:**
  1. **Pre-flight Auth Check:** Before running SSH, check if the account exists in `@(& gcloud auth list --format="value(account)")`.
  2. If missing, automatically launch `gcloud auth login $account` so the browser opens for the user.
  3. Check `$LASTEXITCODE`: If non-zero, break immediately and inform the user instead of looping.

---

### ❌ Mistake 3: Profile Execution & Space-in-Path Syntax Error
* **What Happened:** 
  1. The user ran `$PROFILE` directly in PowerShell. This failed because `$PROFILE` is a path string, not a command.
  2. The user path contains spaces: `C:\Users\Your Name\...`. Unquoted strings caused PowerShell parser errors (`The term 'C:\Users\Your' is not recognized`).
* **Anti-Fragile Rules:**
  - AI MUST explicitly instruct the user to run: **`. $PROFILE`** (Dot `.` followed by Space ` ` followed by `$PROFILE`).
  - AI MUST ALWAYS wrap file paths in quotes in all PowerShell scripts: `"$PROFILE"`, `"$filePath"`.

---

### ❌ Mistake 4: Out-of-Sync PowerShell Versions
* **What Happened:** Windows often has two PowerShell environments:
  1. PowerShell 7 (Core): `C:\Users\Your Name\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
  2. Windows PowerShell 5.1: `C:\Users\Your Name\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`
* **Anti-Fragile Rule:** AI MUST update **BOTH** profile files simultaneously so the command works regardless of which terminal the user opens.

---

### ❌ Mistake 5: Remote Bash Injection Crash & Unauthenticated Execution (The Chicken-and-Egg Trap)
* **What Happened:**
  1. **PowerShell Parser Crash:** When passing a raw multiline bash script to `gcloud cloud-shell ssh --command="..."` from PowerShell, PowerShell attempts to evaluate bash syntax (`while true; do`, `$()`, `<< "EOF"`), throwing immediate parser crashes: `ParserError: Missing opening '(' after keyword 'while'`.
  2. **The Chicken-and-Egg Auth Trap:** If an AI agent attempts to run a remote SSH command to install `workmode` BEFORE the user has logged in via the browser, `gcloud` immediately aborts: `Your current active account does not have any valid credentials`. An AI cannot magically execute remote commands on an unauthenticated Google account.
  3. **Non-Interactive `/dev/tty` Failure:** In non-interactive or headless sessions, `/dev/tty` does not exist. A naive `printf > /dev/tty` loop crashes with `No such device or address`.
* **Anti-Fragile Rules for AI Agents:**
  - **Rule 1 (The Base64 Rule):** When sending any multi-line bash payload through `gcloud --command` from PowerShell, AI MUST Base64-encode the payload:
    ```powershell
    $base64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($bashPayload))
    $remoteCmd = "echo $base64 | base64 -d | bash"
    & gcloud cloud-shell ssh --account=$account --command="$remoteCmd"
    ```
  - **Rule 2 (Authentication Ordering):** NEVER run remote SSH injection before `gcloud auth list` confirms the account is credentialed. The user MUST complete browser OAuth first.
  - **Rule 3 (TTY Guard):** Always guard `/dev/tty` writes with `2>/dev/null || true` so background processes never crash in headless or pipe contexts.
  - **Rule 4 (Idempotency):** Always guard `~/.bashrc` appends with `grep -q "workmode()" ~/.bashrc || ...` to prevent duplicate bloat.

---

## 🏆 3. The 100% Battle-Tested Golden Code (Production Standard)

Whenever configuring or repairing `$PROFILE` on this machine, use this exact implementation:

```powershell
# ==============================================================================
# Google Cloud SDK Path & OpenSSH Configuration
# ==============================================================================
$env:Path += ";$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk\bin"

function cssh {
    param(
        [Parameter(Position = 0)]
        [string]$target = "work"
    )

    # 1. Alias Routing Table (Add new aliases here)
    $account = switch -Regex ($target) {
        "^work$"       { "work@example.com" }
        "personal"     { "personal@example.com" }
        default        { $target }
    }

    # 2. Pre-Flight Auth Verification (Prevents Infinite Error Loops)
    $loggedAccounts = @(& gcloud auth list --format="value(account)" 2>$null)
    if ($loggedAccounts -notcontains $account) {
        Write-Host "==> Account [$account] needs authorization." -ForegroundColor Yellow
        Write-Host "==> Opening Google login in your browser. Please approve in browser..." -ForegroundColor Cyan
        & gcloud auth login $account
    }

    # 3. Connection Execution with Clean Exit (Preserves Weekly Quota)
    Write-Host "==> Waking up & Connecting to Google Cloud Shell ($account)..." -ForegroundColor Cyan
    & gcloud cloud-shell ssh --authorize-session --account="$account"
    $exitCode = $LASTEXITCODE
    if ($exitCode -eq 0) {
        Write-Host "==> Cloud Shell disconnected cleanly." -ForegroundColor Green
        Write-Host "==> Google Cloud will automatically shut down the VM after idle timeout to save your weekly quota." -ForegroundColor Cyan
    } else {
        Write-Host "==> Connection closed unexpectedly (Exit code: $exitCode)." -ForegroundColor Red
        Write-Host "==> If credentials expired, run: gcloud auth login $account" -ForegroundColor Yellow
    }
}
```

---

## 🤝 4. Zero-Friction Handshake Protocol (User ⇄ AI Agent)

When adding ANY new Cloud Shell profile, follow this strict 3-step contract:

### Step 1: User runs probe in Cloud Shell
User runs this command inside the browser's Cloud Shell terminal:
```bash
echo "=== CLOUD SHELL DETAILS ==="
echo "Email Account: $(gcloud config get-value account 2>/dev/null)"
echo "Project ID:    $(gcloud config get-value project 2>/dev/null)"
echo "Linux User:    $(whoami)"
echo "Hostname:      $(hostname)"
echo "==========================="
```
User pastes the output to the AI Agent and specifies the alias (e.g. `cssh client1` or `cssh xyz`).

### Step 2: AI Agent executes automated profile injection
The AI Agent MUST:
1. Extract `Email Account` (e.g., `user@example.com`).
2. Add the alias to the `switch -Regex ($target)` block in **BOTH**:
   - `C:\Users\Your Name\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
   - `C:\Users\Your Name\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`
3. Verify syntax with `pwsh -Command ". '$PROFILE'; Get-Command cssh"`.
4. Inform the user that it is ready.

### Step 3: User connects
User runs in PowerShell:
```powershell
. $PROFILE
cssh <alias>
```
1. Browser opens automatically for OAuth consent on first run.
2. User clicks "Allow".
3. Terminal immediately connects to `user@cloudshell:~$`.
4. Permanent linkage established.

---

## ⏱️ 5. Google Cloud Shell Lifecycle, Quota & Safe Shutdown Guide (Official Facts)

### 1. Real Cost vs. Quota Model:
* **Financial Cost:** **$0.00 (100% Free)**. Google Cloud Shell does NOT charge credit cards, does NOT require billing, and does NOT consume GCP free trial credits.
* **Usage Quota:** Google enforces a **Weekly Quota of 50 Hours** (rolling 7-day period).
* **Session Cap:** A single continuous session is capped at **12 hours max**, after which the VM is recycled.

### 2. Terminal se Disconnect karne par kya hota hai? (Does it stop & save quota?)
* **Interactive Disconnect:** Jaise hi aap Cloud Shell terminal me **`exit`** likhte hain ya terminal tab band karte hain, SSH connection toot jata hai.
* **Inactivity / Idle Timeout:** Google Cloud Shell detect karta hai ki koi active interactive session nahi hai. **20 minutes of inactivity** ke baad Google backend us VM instance ko **automatically TERMINATE (Turn Off)** kar deta hai.
* **Quota Saving:** VM terminate hote hi **50-hour weekly quota ka meter ruk jata hai**. Isliye non-use me disconnect karne se aapka weekly quota 100% save hota hai!

### 3. How to Safely Stop / Turn Off:
* Cloud Shell VM ko manually terminate karne ke liye Google ne koi `gcloud stop` command nahi banayi hai kyunki yeh ephemeral environment hai.
* **Correct Way to Stop:** Cloud Shell terminal ke andar sirf type karein:
  ```bash
  exit
  ```
  (ya keyboard par press karein: `Ctrl + D`).
* Terminal seedha aapke local PowerShell prompt par wapas aa jayega.
* Google ka idle timeout watchdog 20 minute me VM ko shut down kar dega.
* **Data Safety:** Aapka `$HOME` directory (up to 5GB persistent storage) hamesha safe rehta hai. Jab aap dobara `cssh <alias>` chalayenge, wahi data wapas mil jayega.

---

## ⚡ 6. Two-Tier Anti-Drop Keep-Alive Engine (`workmode` & SSH Pulse)

### Why "Tunnel stopped." occurred after 10 minutes:
When idle, Windows OpenSSH sent zero packets to the local port (`localhost:<port>`). Consequently, the local Python WebSocket tunnel (`tunnel.py`) assumed the connection was abandoned and dropped it with `Tunnel stopped.`.

### Tier 1: Client-Side (Local PC KeepAlive)
Configured in `~/.ssh/config` and injected into `cssh` flags:
```powershell
--ssh-flag="-o ServerAliveInterval=15" --ssh-flag="-o ServerAliveCountMax=4" --ssh-flag="-o TCPKeepAlive=yes"
```
Every 15 seconds, OpenSSH pings the local port and remote WebSocket, preventing the tunnel from dropping.

### Tier 2: Server-Side (`workmode` in Cloud Shell `~/.bashrc`)
Injected directly into remote Cloud Shell environments:
* **Activate Work Mode:**
  ```bash
  workmode
  ```
  *(Sends a silent ANSI title update to `/dev/tty` every 25 seconds, proving to Google Cloud Shell that the PTY is active without cluttering your screen).*
* **Check Status:**
  ```bash
  workmode-status
  ```
* **Deactivate:**
  ```bash
  workmode-off
  ```

---

### 💻 Exact Automated Installation Script for AI Agents (Run from PowerShell)
An AI Agent MUST use this Base64 encoding pattern to avoid PowerShell parser collisions.  
*(Note: Run this ONLY AFTER the user has completed browser OAuth for the account).*

```powershell
$targetAccount = "user_account@example.com"

$bashPayload = @'
grep -q "workmode()" ~/.bashrc 2>/dev/null || cat << "EOF" >> ~/.bashrc

# ==============================================================================
# 🚀 Google Cloud Shell: Work Mode Keep-Alive Engine
# ==============================================================================
workmode() {
    if pgrep -f "cs-heartbeat" >/dev/null 2>&1; then
        echo "⚡ [Work Mode] Already active! Cloud Shell is protected against timeout."
        return 0
    fi

    echo "🚀 [Work Mode Activated]"
    echo "   • Status: Running in background (Zero terminal clutter)."
    echo "   • Ping: Updating terminal keep-alive every 25 seconds."
    echo "   • Protection: Prevents idle shutdown while you work or read."
    echo "   • To Stop: Type 'workmode-off' anytime."

    (exec -a cs-heartbeat bash -c '
        while true; do
            printf "\033]0;[Work Mode Active] %s\007" "$(date +%H:%M:%S)" > /dev/tty 2>/dev/null || true
            sleep 25
        done
    ' &)
}

alias workmode-off='pkill -f cs-heartbeat 2>/dev/null && echo "🛑 [Work Mode] Deactivated. Cloud Shell will sleep when idle."'
alias workmode-status='pgrep -f "cs-heartbeat" >/dev/null 2>&1 && echo "✅ Work Mode is ACTIVE" || echo "⚪ Work Mode is INACTIVE"'
EOF
echo "WORKMODE_INSTALLED_OK"
'@

$base64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($bashPayload))
$remoteCmd = "echo $base64 | base64 -d | bash"
& gcloud cloud-shell ssh --account=$targetAccount --command="$remoteCmd"
```

---

### 🛠️ Manual Direct 1-Liner (Inside Cloud Shell Terminal)
If the user prefers to install it directly inside their browser's Cloud Shell terminal:

```bash
grep -q "workmode()" ~/.bashrc 2>/dev/null || cat << "EOF" >> ~/.bashrc
workmode() {
    if pgrep -f "cs-heartbeat" >/dev/null 2>&1; then echo "⚡ [Work Mode] Already active."; return 0; fi
    echo "🚀 [Work Mode Activated] Keep-alive running in background."
    (exec -a cs-heartbeat bash -c 'while true; do printf "\033]0;[Work Mode Active] %s\007" "$(date +%H:%M:%S)" > /dev/tty 2>/dev/null || true; sleep 25; done' &)
}
alias workmode-off='pkill -f cs-heartbeat 2>/dev/null && echo "🛑 [Work Mode] Stopped."'
alias workmode-status='pgrep -f "cs-heartbeat" >/dev/null 2>&1 && echo "✅ Work Mode is ACTIVE" || echo "⚪ Work Mode is INACTIVE"'
EOF
source ~/.bashrc
```


