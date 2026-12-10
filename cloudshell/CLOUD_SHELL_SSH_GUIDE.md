# 🚀 Google Cloud Shell to Local PC (Native Terminal SSH) Guide

Yeh guide ek complete operational cheatsheet hai jisse aap **kisi bhi Google Cloud Shell account** ko apne Windows PC ke PowerShell / Windows Terminal tab ke andar seedha (Codespaces aur Lightning AI ki tarah) connect kar sakte hain bina kisi PuTTY popup ya premature disconnect ke.

---

## 📌 1. Architecture & Background (Yeh Kaise Kaam Karta Hai)

1. **Native OpenSSH (`ssh.exe`):**
   * Path: `C:\Windows\System32\OpenSSH\ssh.exe`
   * Modern Windows 10/11 me native SSH client built-in hota hai.
2. **PuTTY Bypass (Permanent Patch):**
   * Google Cloud SDK purane zamane ke liye PuTTY use karta tha.
   * Humne ise permanently native OpenSSH par lock kar diya hai:
     * `gcloud config set ssh/putty_force_connect False`
     * File: `$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk\lib\googlecloudsdk\command_lib\util\ssh\ssh.py` (`Suite.OPENSSH`).
3. **Keep-Alive Configuration (Anti-Drop):**
   * `$HOME\.ssh\config` me `Host localhost 127.0.0.1` ke liye `ServerAliveInterval 15` configured hai.
   * `cssh` function me `--ssh-flag="-o ServerAliveInterval=15"` pass hota hai taaki local tunnel 10 minute me band na ho.
4. **PowerShell Profile Helper (`cssh`):**
   * PowerShell 7: `$HOME\Documents\PowerShell\Microsoft.PowerShell_profile.ps1`
   * Windows PowerShell 5.1: `$HOME\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1`

---

## ⚡ 2. Quick 3-Step Process (Kisi bhi Nayi Email ID ke liye)

### Step 1: Remote Cloud Shell me Probe chalayein
Naye Google Cloud Shell ke browser terminal me yeh one-liner chalayein:
```bash
echo "=== CLOUD SHELL DETAILS ==="
echo "Email Account: $(gcloud config get-value account 2>/dev/null)"
echo "Project ID:    $(gcloud config get-value project 2>/dev/null)"
echo "Linux User:    $(whoami)"
echo "Hostname:      $(hostname)"
echo "==========================="
```

---

### Step 2: AI Agent ko Output dein (Ya Khud Alias jodein)
AI agent ko bolen: *"Ise alias `cssh <naam>` me daal do."*  
Ya manual edit ke liye (`notepad $PROFILE`):

```powershell
$account = switch -Regex ($target) {
    "^work$"       { "work@example.com" }
    "personal"     { "personal@example.com" }
    "nayaprofile"  { "yournewemail@example.com" }       # <--- Yahan naya alias dalein
    default        { $target }
}
```

> 💡 **Direct Mode:** Aap bina alias add kiye bhi direct chalayein: `cssh yournewemail@example.com`

---

### Step 3: Reload karein aur Connect karein

PowerShell me yeh 2 commands chalayein:
```powershell
. $PROFILE
cssh nayaprofile
```

**Pehli baar kya hoga:**
* Smart `cssh` script detect karegi ki account logged in nahi hai.
* Terminal bolega: `==> Opening Google login in your browser...`
* Browser me Google sign-in window khulegi. Nayi email select karke **"Allow"** karein.
* Browser approve hote hi seedha aapke isi PowerShell tab ke andar Cloud Shell khul jayega:
  ```bash
  username@cloudshell:~$
  ```

---

## 🚀 3. Continuous Work Mode (`workmode` Engine)

Cloud Shell me connect hone ke baad, agar aap bina disconnect hue continuous kaam karna chahte hain:

Terminal ke andar type karein:
```bash
workmode
```
* **Status:** Background me silent pulse chalu ho jayega jo har 25 second me terminal title update karega.
* **Benefit:** Google Cloud Shell ka 20-minute idle detector session ko kabhi band nahi karega.
* **To Stop:** Type karein `workmode-off`.

> 💡 **Agar kisi naye account me `workmode` na mile, toh Cloud Shell me yeh 1-liner paste kar dein:**
> ```bash
> grep -q "workmode()" ~/.bashrc 2>/dev/null || cat << "EOF" >> ~/.bashrc
> workmode() {
>     if pgrep -f "cs-heartbeat" >/dev/null 2>&1; then echo "⚡ [Work Mode] Already active."; return 0; fi
>     echo "🚀 [Work Mode Activated] Keep-alive running in background."
>     (exec -a cs-heartbeat bash -c 'while true; do printf "\033]0;[Work Mode Active] %s\007" "$(date +%H:%M:%S)" > /dev/tty 2>/dev/null || true; sleep 25; done' &)
> }
> alias workmode-off='pkill -f cs-heartbeat 2>/dev/null && echo "🛑 [Work Mode] Stopped."'
> alias workmode-status='pgrep -f "cs-heartbeat" >/dev/null 2>&1 && echo "✅ Work Mode is ACTIVE" || echo "⚪ Work Mode is INACTIVE"'
> EOF
> source ~/.bashrc
> ```

---

## 🛑 4. Safe Disconnect & Quota Saving

Google Cloud Shell me **50 ghante per week** ka free quota hota hai. Kaam khatam hone par quota bachane ke liye:

Terminal me sirf type karein:
```bash
exit
```
* Connection turant band ho jayega.
* Script terminal wapas PowerShell par le aayegi.
* Google backend 20 minute ke idle timeout ke baad VM ko automatically turn off kar dega, jisse **weekly quota freeze/save ho jayega**!

---

## 🛠️ 5. Complete Reference Code for `$PROFILE`

```powershell
# Google Cloud SDK binary path
$env:Path += ";$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk\bin"

function cssh {
    param(
        [Parameter(Position = 0)]
        [string]$target = "work"
    )

    # 1. Alias mapping
    $account = switch -Regex ($target) {
        "^work$"       { "work@example.com" }
        "personal"     { "personal@example.com" }
        default        { $target }
    }

    # 2. Pre-flight authentication
    $loggedAccounts = @(& gcloud auth list --format="value(account)" 2>$null)
    if ($loggedAccounts -notcontains $account) {
        Write-Host "==> Account [$account] needs authorization." -ForegroundColor Yellow
        Write-Host "==> Opening Google login in your browser. Please approve in browser..." -ForegroundColor Cyan
        & gcloud auth login $account
    }

    # 3. Connection with Keep-Alive & Clean Disconnect
    Write-Host "==> Waking up & Connecting to Google Cloud Shell ($account)..." -ForegroundColor Cyan
    & gcloud cloud-shell ssh --authorize-session --account="$account" --ssh-flag="-o ServerAliveInterval=15" --ssh-flag="-o ServerAliveCountMax=4" --ssh-flag="-o TCPKeepAlive=yes"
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
