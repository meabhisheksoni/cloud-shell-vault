# ==============================================================================
# Google Cloud Shell Native SSH Engine for Windows (Local PC)
# Multi-account SSH shortcut manager, keep-alive engine & automatic phone bridge.
# Enables shortcuts like: csshwork, csshdev1, csshpersonal, csshphonework
# ==============================================================================

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$List,
    [switch]$Interactive,
    [switch]$SetupGitHub,
    [switch]$SyncGitHub,
    [switch]$SyncSshConfig,
    [switch]$Wake,
    [switch]$ChromeDebug,
    [string]$Connect
)

# ------------------------------------------------------------------------------
# 1. Environment & Path Initialization
# ------------------------------------------------------------------------------
$gcloudBin = "$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk\bin"
if ((Test-Path $gcloudBin) -and ($env:Path -notlike "*$gcloudBin*")) {
    $env:Path += ";$gcloudBin"
}

$aliasesFile = Join-Path $HOME ".cloudshell-aliases.json"
$ghTokenFile = Join-Path (Join-Path $HOME ".cloudshell") "gh-token.dpapi"
$script:LastVaultProvisionOk = $true
$script:EngineRoot = if ($PSScriptRoot) { $PSScriptRoot } elseif ($PSCommandPath) { Split-Path -Parent $PSCommandPath } else { Join-Path $HOME ".cloudshell" }

# ------------------------------------------------------------------------------
# 2. Alias Storage Management (Supports Rich Metadata & String Backwards-Compat)
# ------------------------------------------------------------------------------
function Get-CloudShellStorage {
    if (-not (Test-Path $aliasesFile)) {
        $defaultConfig = @{
            aliases = @{}
        }
        $json = $defaultConfig | ConvertTo-Json -Depth 4
        Set-Content -Path $aliasesFile -Value $json -Encoding UTF8
        return @{}
    }

    try {
        $data = Get-Content -Path $aliasesFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $result = @{}
        if ($data.aliases) {
            foreach ($prop in $data.aliases.PSObject.Properties) {
                if ($prop.Value -is [string]) {
                    $result[$prop.Name] = @{
                        email     = [string]$prop.Value
                        projectId = ""
                        linuxUser = ""
                        hostname  = ""
                    }
                } else {
                    $valObj = $prop.Value
                    $result[$prop.Name] = @{
                        email            = if ($valObj.email) { [string]$valObj.email } else { "" }
                        projectId        = if ($valObj.projectId) { [string]$valObj.projectId } else { "" }
                        linuxUser        = if ($valObj.linuxUser) { [string]$valObj.linuxUser } else { "" }
                        hostname         = if ($valObj.hostname) { [string]$valObj.hostname } else { "" }
                        addedAt          = if ($valObj.addedAt) { [string]$valObj.addedAt } else { "" }
                        githubSyncedHash = if ($valObj.githubSyncedHash) { [string]$valObj.githubSyncedHash } else { "" }
                    }
                }
            }
        }
        return $result
    } catch {
        Write-Warning "Could not parse $aliasesFile. Using empty alias list."
        return @{}
    }
}

function Save-CloudShellStorage {
    param([hashtable]$AliasesMap)
    $configObj = @{ aliases = $AliasesMap }
    $json = $configObj | ConvertTo-Json -Depth 4
    Set-Content -Path $aliasesFile -Value $json -Encoding UTF8
}

# ------------------------------------------------------------------------------
# 2b. 1-Time DPAPI GitHub Token Vault & Headless Multi-Cloud-Shell Auto-Sync
#     (Token NEVER enters git; encrypted on local PC and synced to ~/.config/gh)
# ------------------------------------------------------------------------------
function Get-GitHubTokenFingerprint {
    param([Parameter(Mandatory = $true)][string]$Token)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Token.Trim()))
        return (-join ($bytes | ForEach-Object { $_.ToString("x2") })).Substring(0, 12)
    } finally {
        $sha.Dispose()
    }
}

function ConvertFrom-SecureStringPlain {
    param([Parameter(Mandatory = $true)][Security.SecureString]$SecureValue)
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureValue)
    try {
        return [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

function Get-SavedGitHubToken {
    if (-not (Test-Path $ghTokenFile)) { return $null }
    try {
        $enc = (Get-Content -Path $ghTokenFile -Raw -Encoding UTF8).Trim()
        if (-not $enc) { return $null }
        $sec = ConvertTo-SecureString -String $enc
        $plain = ConvertFrom-SecureStringPlain -SecureValue $sec
        if ($plain) { return $plain.Trim() }
        return $null
    } catch {
        return $null
    }
}

function Save-SavedGitHubToken {
    param([Parameter(Mandatory = $true)][string]$Token)
    $dir = Split-Path -Parent $ghTokenFile
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $sec = ConvertTo-SecureString -String $Token.Trim() -AsPlainText -Force
    $enc = ConvertFrom-SecureString -SecureString $sec
    Set-Content -Path $ghTokenFile -Value $enc -Encoding UTF8
}

function Test-GitHubToken {
    param([Parameter(Mandatory = $true)][string]$Token)
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $headers = @{
            Authorization = "Bearer $($Token.Trim())"
            "User-Agent"  = "cloud-shell-vault"
            Accept        = "application/vnd.github+json"
        }
        $user = Invoke-RestMethod -Uri "https://api.github.com/user" -Headers $headers -TimeoutSec 10
        return @{ ok = $true; login = [string]$user.login; offline = $false }
    } catch {
        $statusCode = $null
        if ($_.Exception.Response) {
            try { $statusCode = [int]$_.Exception.Response.StatusCode } catch {}
        }
        if ($statusCode -in @(401, 403)) {
            return @{ ok = $false; status = $statusCode; offline = $false }
        }
        return @{ ok = $false; status = "offline"; offline = $true }
    }
}

function Sync-CloudShellGitHubAuth {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Account,
        [string]$AliasKey = ""
    )

    $token = Get-SavedGitHubToken
    if (-not $token) {
        Write-Warning "No 1-time GitHub token saved yet on this PC. Run Set-CloudShellGitHubAuth or Link-CloudShell.bat first."
        return $false
    }

    $tokenHash = Get-GitHubTokenFingerprint -Token $token
    $tokenB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($token))
    $syncTemplate = @'
set -euo pipefail
GH_TOK="$(printf '%s' '__TOKEN_B64__' | base64 -d)"
GH_ENV_DIR="$HOME/.config/cloudshell-vault"
GH_ENV_FILE="$GH_ENV_DIR/gh.env"
mkdir -p "$GH_ENV_DIR"
chmod 700 "$GH_ENV_DIR"
if [[ "$GH_TOK" == github_pat_* ]]; then
  umask 077
  printf "export GH_TOKEN='%s'\n" "$GH_TOK" > "$GH_ENV_FILE"
  chmod 600 "$GH_ENV_FILE"
  export GH_TOKEN="$GH_TOK"
  printf '%s\n' "$GH_TOK" | gh auth login --hostname github.com --git-protocol https --with-token >/dev/null 2>&1 || true
else
  rm -f "$GH_ENV_FILE"
  unset GH_TOKEN GITHUB_TOKEN || true
  printf '%s\n' "$GH_TOK" | gh auth login --hostname github.com --git-protocol https --with-token
fi
unset GH_TOK
gh auth setup-git >/dev/null 2>&1 || true
if [ -z "$(git config --global user.name 2>/dev/null || true)" ] || [ -z "$(git config --global user.email 2>/dev/null || true)" ]; then
  GH_ID_JSON="$(gh api user --jq '{login:.login,id:.id}' 2>/dev/null || true)"
  if [ -n "$GH_ID_JSON" ]; then
    GH_LOGIN="$(printf '%s' "$GH_ID_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("login",""))' 2>/dev/null || true)"
    GH_UID="$(printf '%s' "$GH_ID_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))' 2>/dev/null || true)"
    [ -n "$GH_LOGIN" ] && [ -z "$(git config --global user.name 2>/dev/null || true)" ] && git config --global user.name "$GH_LOGIN"
    [ -n "$GH_LOGIN" ] && [ -n "$GH_UID" ] && [ -z "$(git config --global user.email 2>/dev/null || true)" ] && git config --global user.email "${GH_UID}+${GH_LOGIN}@users.noreply.github.com"
  fi
fi
for rc in "$HOME/.bashrc" "$HOME/.profile"; do
  if [ -f "$rc" ] && ! grep -q "CLOUD-SHELL-VAULT-AUTH" "$rc" 2>/dev/null; then
    printf '\n# >>> CLOUD-SHELL-VAULT-AUTH >>>\n[ -f "$HOME/.config/cloudshell-vault/gh.env" ] && . "$HOME/.config/cloudshell-vault/gh.env"\n# <<< CLOUD-SHELL-VAULT-AUTH <<<\n' >> "$rc"
  fi
done
gh auth status
'@
    $syncScript = ($syncTemplate -replace '__TOKEN_B64__', $tokenB64) -replace "`r", ""
    $syncB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($syncScript))
    & gcloud cloud-shell ssh --authorize-session --account="$Account" --command="echo $syncB64 | base64 -d | bash"
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "GitHub auth sync exited with code $LASTEXITCODE for [$Account]."
        return $false
    }

    if ($AliasKey) {
        $map = Get-CloudShellStorage
        if ($map.ContainsKey($AliasKey)) {
            $map[$AliasKey].githubSyncedHash = $tokenHash
            Save-CloudShellStorage -AliasesMap $map
        }
    }
    Write-Host "[OK] GitHub CLI, Git HTTPS & Actions synced silently to [$Account]." -ForegroundColor Green
    return $true
}

function Set-CloudShellGitHubAuth {
    [CmdletBinding()]
    param(
        [switch]$Force,
        [switch]$SyncAll
    )

    $existing = Get-SavedGitHubToken
    if ($existing -and (-not $Force)) {
        $check = Test-GitHubToken -Token $existing
        if ($check.ok -or $check.offline) {
            $who = if ($check.login) { "@$($check.login)" } else { "offline-cached" }
            Write-Host "[OK] 1-Time GitHub Build Token already active on this PC ($who)." -ForegroundColor Green
            return $true
        }
        Write-Warning "Saved GitHub token is invalid or revoked (HTTP $($check.status)). Refreshing..."
    }

    $chosenToken = $null

    # Try reusing valid local Windows gh CLI login first if available
    $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
    if ($ghCmd) {
        $localTok = (& $ghCmd.Source auth token 2>$null)
        if ($LASTEXITCODE -eq 0 -and $localTok) {
            $localCheck = Test-GitHubToken -Token ([string]$localTok)
            if ($localCheck.ok) {
                $reuse = Read-Host "Detected active Windows GitHub login (@$($localCheck.login)). Reuse across all Cloud Shells? [Y/n]"
                if (-not $reuse -or $reuse.Trim().ToLower() -eq 'y') {
                    $chosenToken = ([string]$localTok).Trim()
                }
            }
        }
    }

    if (-not $chosenToken) {
        Write-Host ""
        Write-Host "==================================================================" -ForegroundColor Cyan
        Write-Host "  1-Time GitHub Build Auto-Auth (Zero Repeated Cloud Shell Login)" -ForegroundColor Green
        Write-Host "==================================================================" -ForegroundColor Cyan
        Write-Host "Why: Cloud Shell has 2 vCPU / 0 Swap (crashes if compiling APKs locally)." -ForegroundColor Gray
        Write-Host "GitHub Actions gives 4 vCPU / 16 GB RAM (no credit card, unlimited public)." -ForegroundColor Gray
        Write-Host "Save 1 token ONCE on this PC (DPAPI-encrypted) -> auto-syncs to ALL Cloud Shells." -ForegroundColor White
        Write-Host ""
        Write-Host "  [1] Open GitHub Classic PAT page (recommended: tick repo, workflow, codespace)" -ForegroundColor Yellow
        if ($ghCmd) {
            Write-Host "  [2] Run 'gh auth login' in browser now and capture token" -ForegroundColor Yellow
        }
        Write-Host "  [S] Skip for now" -ForegroundColor DarkGray
        $mode = (Read-Host "Choose [1/2/S]").Trim().ToUpper()

        if ($mode -eq '2' -and $ghCmd) {
            & $ghCmd.Source auth login -h github.com -p https -w -s repo,workflow,codespace
            $captured = (& $ghCmd.Source auth token 2>$null)
            if ($LASTEXITCODE -eq 0 -and $captured) {
                $chosenToken = ([string]$captured).Trim()
            }
        } elseif ($mode -ne 'S' -and $mode -ne '') {
            $patUrl = "https://github.com/settings/tokens/new?description=CloudShell-Builder&scopes=repo,workflow,codespace"
            Write-Host "==> Opening GitHub token generator in your browser..." -ForegroundColor Cyan
            Write-Host "    URL: $patUrl" -ForegroundColor DarkGray
            try { Start-Process $patUrl } catch {}
            Write-Host "    Click 'Generate token', copy the token, and paste below." -ForegroundColor Gray
            $secIn = Read-Host "Paste GitHub Token (hidden input)" -AsSecureString
            $chosenToken = (ConvertFrom-SecureStringPlain -SecureValue $secIn).Trim()
        } elseif ($mode -eq '') {
            $patUrl = "https://github.com/settings/tokens/new?description=CloudShell-Builder&scopes=repo,workflow,codespace"
            Write-Host "==> Opening GitHub token generator in your browser..." -ForegroundColor Cyan
            try { Start-Process $patUrl } catch {}
            $secIn = Read-Host "Paste GitHub Token (hidden input, or press Enter to skip)" -AsSecureString
            $chosenToken = (ConvertFrom-SecureStringPlain -SecureValue $secIn).Trim()
        }
    }

    if (-not $chosenToken) {
        Write-Host "[!] Skipped GitHub token setup. Run 'Set-CloudShellGitHubAuth' anytime later." -ForegroundColor Yellow
        return $false
    }

    $verify = Test-GitHubToken -Token $chosenToken
    if (-not $verify.ok) {
        if ($verify.offline) {
            $saveOffline = Read-Host "Could not reach api.github.com to verify token online. Save anyway? [y/N]"
            if ($saveOffline.Trim().ToLower() -ne 'y') { return $false }
        } else {
            Write-Warning "GitHub rejected that token (HTTP $($verify.status)). Check scopes/expiry and retry."
            return $false
        }
    }

    Save-SavedGitHubToken -Token $chosenToken
    $whoText = if ($verify.login) { "@$($verify.login)" } else { "saved" }
    Write-Host "[OK] Encrypted GitHub token saved locally at $ghTokenFile ($whoText)." -ForegroundColor Green

    $map = Get-CloudShellStorage
    if ($map.Count -gt 0) {
        $doSync = if ($SyncAll) { 'y' } else { Read-Host "Sync this GitHub auth automatically to your saved Cloud Shell accounts ($($map.Keys -join ', '))? [Y/n]" }
        if (-not $doSync -or $doSync.Trim().ToLower() -eq 'y') {
            foreach ($k in @($map.Keys | Sort-Object)) {
                $em = if ($map[$k].email) { $map[$k].email } else { [string]$map[$k] }
                if ($em) {
                    Write-Host "==> Syncing GitHub auth to [$k] ($em)..." -ForegroundColor Cyan
                    Sync-CloudShellGitHubAuth -Account $em -AliasKey $k | Out-Null
                }
            }
        }
    }
    return $true
}

# ------------------------------------------------------------------------------
# 3. Dynamic Shortcut & Phone Helper Registration (e.g. csshdev1, csshphonedev1)
# ------------------------------------------------------------------------------
function Register-SingleCloudShellShortcut {
    param(
        [Parameter(Mandatory = $true)][string]$ShortcutName,
        [Parameter(Mandatory = $true)][string]$AliasKey
    )

    $csshBlock = [ScriptBlock]::Create("cssh '$AliasKey' @args")
    Set-Item -Path "Function:global:cssh$ShortcutName" -Value $csshBlock -Force -ErrorAction SilentlyContinue

    $phoneBlock = [ScriptBlock]::Create("cssh '$AliasKey' -ForcePhone @args")
    Set-Item -Path "Function:global:csshphone$ShortcutName" -Value $phoneBlock -Force -ErrorAction SilentlyContinue
}

function Register-CloudShellDynamicShortcuts {
    $map = Get-CloudShellStorage
    foreach ($aliasKey in $map.Keys) {
        $cleanKey = $aliasKey -replace '^(c?ssh)', ''
        if (-not $cleanKey) { $cleanKey = $aliasKey }

        Register-SingleCloudShellShortcut -ShortcutName $cleanKey -AliasKey $aliasKey
        if ($cleanKey -ne $aliasKey) {
            Register-SingleCloudShellShortcut -ShortcutName $aliasKey -AliasKey $aliasKey
        }
    }
}

# ------------------------------------------------------------------------------
# 4. Interactive 1-Click Multi-Line Probe Linker
# ------------------------------------------------------------------------------
function ConvertFrom-CloudShellProbeText {
    <#
    .SYNOPSIS
    Extracts Email Account, Project ID, Linux User, and Hostname from Cloud Shell probe text.
    #>
    param([string]$Text)
    $parsed = @{ email = ""; projectId = ""; linuxUser = ""; hostname = "" }
    if (-not $Text) { return $parsed }

    if ($Text -match '(?m)^[ \t]*Email Account:[ \t]*([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})') {
        $parsed.email = $matches[1].Trim()
    } elseif ($Text -match '([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})') {
        $parsed.email = $matches[1].Trim()
    }
    if ($Text -match '(?m)^[ \t]*Project ID:[ \t]*(\S[^\r\n]*)') {
        $p = $matches[1].Trim()
        if ($p -ne '(unset)') { $parsed.projectId = $p }
    }
    if ($Text -match '(?m)^[ \t]*Linux User:[ \t]*(\S[^\r\n]*)') {
        $parsed.linuxUser = $matches[1].Trim()
    }
    if ($Text -match '(?m)^[ \t]*Hostname:[ \t]*(\S[^\r\n]*)') {
        $parsed.hostname = $matches[1].Trim()
    }
    return $parsed
}

function Start-CloudShellInteractiveLinker {
    [CmdletBinding()]
    param()

    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Google Cloud Shell Shortcut & Multi-Account Linker" -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "Link any Google Cloud Shell to your PC in 1 step." -ForegroundColor White
    Write-Host ""
    $probeOneLiner = 'printf ''Email Account: %s\nProject ID:    %s\nLinux User:    %s\nHostname:      %s\n'' "$(gcloud config get-value account 2>/dev/null)" "$(gcloud config get-value project 2>/dev/null)" "$(whoami)" "$(hostname)"'
    Write-Host "[Step 1] Copy & run this command inside Google Cloud Shell (website):" -ForegroundColor Yellow
    Write-Host "  $probeOneLiner" -ForegroundColor Gray
    Write-Host ""

    # Ensure profile installer has run and keep ~/.cloudshell/{cloudshell-ssh.ps1,cloudshell-proxy.py} synced with updates
    $permanentScript = Join-Path (Join-Path $HOME ".cloudshell") "cloudshell-ssh.ps1"
    if (-not (Test-Path $permanentScript)) {
        Write-Host "==> Initializing profile environment on this PC..." -ForegroundColor Yellow
        Install-CloudShellProfile
        Write-Host ""
    } elseif ($script:EngineRoot -and (Join-Path $script:EngineRoot "cloudshell-ssh.ps1") -ne $permanentScript) {
        $srcSelf = Join-Path $script:EngineRoot "cloudshell-ssh.ps1"
        if (Test-Path $srcSelf) {
            try {
                $srcHash = (Get-FileHash -Path $srcSelf -Algorithm SHA256).Hash
                $dstHash = (Get-FileHash -Path $permanentScript -Algorithm SHA256).Hash
                if ($srcHash -ne $dstHash) {
                    Copy-Item -Path $srcSelf -Destination $permanentScript -Force
                    Write-Host "==> Upgraded installed SSH engine at $permanentScript" -ForegroundColor Green
                }
            } catch {}
        }
    }
    Sync-CloudShellProxyFile -SourceRoot $script:EngineRoot | Out-Null

    $rawText = ""
    $clipboardContent = ""
    try {
        $clipboardContent = Get-Clipboard -Raw -ErrorAction SilentlyContinue
    } catch {
        $clipboardContent = ""
    }

    $hasClipboardProbe = ($clipboardContent -match '(?m)^[ \t]*Email Account:[ \t]*([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})')
    $savedAliases = Get-CloudShellStorage
    if ((-not $hasClipboardProbe) -and ($savedAliases.Count -gt 0)) {
        $hasToken = [bool](Get-SavedGitHubToken)
        $defAction = if (-not $hasToken) { "2" } else { "1" }
        Write-Host "What would you like to do?" -ForegroundColor Yellow
        Write-Host "  [1] Link a new Cloud Shell shortcut (paste probe text)" -ForegroundColor White
        Write-Host "  [2] Setup / Sync 1-Time GitHub Build Auto-Auth (for Actions + Codespaces across all Cloud Shells)" -ForegroundColor Cyan
        $actionChoice = (Read-Host "Select [1/2] (Enter=$defAction)").Trim()
        if (-not $actionChoice) { $actionChoice = $defAction }
        if ($actionChoice -eq '2') {
            Set-CloudShellGitHubAuth -Force:$hasToken -SyncAll | Out-Null
            Write-Host ""
            Read-Host "Press Enter to exit..."
            return
        }
    }

    if ($clipboardContent -match '(?m)^[ \t]*Email Account:[ \t]*([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,})') {
        Write-Host "[+] Cloud Shell probe metadata detected in your Clipboard!" -ForegroundColor Green
        Write-Host "------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host $clipboardContent.Trim() -ForegroundColor Gray
        Write-Host "------------------------------------------------------------------" -ForegroundColor DarkGray
        $choice = Read-Host "Use these clipboard details? [Y/n]"
        if (-not $choice -or $choice.Trim().ToLower() -eq 'y') {
            $rawText = $clipboardContent
        }
    }

    if (-not $rawText) {
        Write-Host "[*] Paste your complete Cloud Shell probe output below." -ForegroundColor Yellow
        Write-Host "   (Paste all lines, then press Enter on an empty line):" -ForegroundColor DarkGray
        Write-Host ""

        $lines = @()
        while ($true) {
            $line = Read-Host
            if ($null -eq $line) { break }
            $trimmed = $line.Trim()
            if ($trimmed -eq "" -and $lines.Count -gt 0) {
                break
            }
            if ($trimmed -ne "") {
                $lines += $line
            }
        }
        $rawText = $lines -join "`n"
    }

    # Extract fields via shared probe parser
    $parsed = ConvertFrom-CloudShellProbeText -Text $rawText
    $email = $parsed.email
    $projectId = $parsed.projectId
    $linuxUser = $parsed.linuxUser
    $hostname = $parsed.hostname

    if (-not $email) {
        $inputEmail = Read-Host "Enter Google Account Email"
        if ($inputEmail) { $email = $inputEmail.Trim() }
    }

    if (-not $email) {
        Write-Error "Google Account Email could not be determined. Aborting."
        Read-Host "Press Enter to exit..."
        return
    }

    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Extracted Cloud Shell Metadata" -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Email Account : $email" -ForegroundColor White
    if ($projectId) { Write-Host "  Project ID    : $projectId" -ForegroundColor White }
    if ($linuxUser) { Write-Host "  Linux User    : $linuxUser" -ForegroundColor White }
    if ($hostname)  { Write-Host "  Hostname      : $hostname" -ForegroundColor White }
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host ""

    Write-Host "Pick a shortcut name for this Cloud Shell instance." -ForegroundColor Yellow
    Write-Host "Examples: dev1, work, client1, lab" -ForegroundColor DarkGray
    $inputShortcut = Read-Host "Enter shortcut name"
    $rawShortcut = if ($inputShortcut) { ($inputShortcut.Trim().ToLower()) -replace '\s+', '' } else { "cs1" }
    # Strip any leading 'cssh' or 'ssh' prefix typed by the user
    $shortcut = $rawShortcut -replace '^(c?ssh)', ''
    if (-not $shortcut) { $shortcut = $rawShortcut }

    # Save to persistent storage
    $map = Get-CloudShellStorage
    $map[$shortcut] = @{
        email     = $email
        projectId = $projectId
        linuxUser = $linuxUser
        hostname  = $hostname
        addedAt   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    }
    Save-CloudShellStorage -AliasesMap $map
    Sync-CloudShellSshConfig -Quiet

    # Define function globally immediately (both cssh<name> and csshphone<name>)
    $funcName = "cssh$shortcut"
    Register-SingleCloudShellShortcut -ShortcutName $shortcut -AliasKey $shortcut
    if ($rawShortcut -ne $shortcut) {
        Register-SingleCloudShellShortcut -ShortcutName $rawShortcut -AliasKey $shortcut
    }

    Write-Host ""
    Write-Host "[OK] Shortcut created successfully: $funcName" -ForegroundColor Green

    # Check OAuth credentials
    $loggedAccounts = @(& gcloud auth list --format="value(account)" 2>$null)
    if ($loggedAccounts -notcontains $email) {
        Write-Host ""
        Write-Host "==> Account [$email] requires one-time Google OAuth authorization." -ForegroundColor Yellow
        $authChoice = Read-Host "Authorize in your web browser right now? [Y/n]"
        if (-not $authChoice -or $authChoice.Trim().ToLower() -eq 'y') {
            Write-Host "==> Opening Google login in your default web browser..." -ForegroundColor Cyan
            & gcloud auth login $email
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "Google login did not complete cleanly (exit code $LASTEXITCODE). Re-run: gcloud auth login $email"
            }
        } else {
            Write-Host "==> Browser will open automatically on your first connection." -ForegroundColor DarkGray
        }
    } else {
        Write-Host "[OK] Google Cloud SDK credentials for [$email] are already active." -ForegroundColor Green
    }

    Write-Host ""
    if (-not (Get-SavedGitHubToken)) {
        $ghChoice = Read-Host "Configure 1-Time GitHub Auto-Auth now (prevents Cloud Shell APK crashes & repeated gh logins)? [Y/n]"
        if (-not $ghChoice -or ($ghChoice.Trim().ToLower() -eq 'y')) {
            Set-CloudShellGitHubAuth | Out-Null
        }
    } else {
        Write-Host "[OK] 1-Time GitHub Build Token ready on this PC (will auto-sync to [$funcName])." -ForegroundColor Green
    }

    Write-Host ""
    $script:LastVaultProvisionOk = $true
    $vaultChoice = Read-Host "Bootstrap cloud-shell-vault (Herdr + CBM + skills) inside [$funcName] now? [Y/n]"
    if (-not $vaultChoice -or ($vaultChoice.Trim().ToLower() -eq 'y')) {
        cssh -Target $shortcut -SetupVault
    } else {
        if (Get-SavedGitHubToken) {
            Sync-CloudShellGitHubAuth -Account $email -AliasKey $shortcut | Out-Null
        }
        Write-Host "  (Optional later: $funcName -SetupVault)" -ForegroundColor DarkGray
    }

    Write-Host ""
    if ($script:LastVaultProvisionOk) {
        Write-Host "==================================================================" -ForegroundColor Green
        Write-Host "  SETUP COMPLETE!" -ForegroundColor Green
    } else {
        Write-Host "==================================================================" -ForegroundColor Yellow
        Write-Host "  SHORTCUT SAVED (VAULT PROVISIONING INCOMPLETE)" -ForegroundColor Yellow
        Write-Host "  Retry anytime via: $funcName -SetupVault" -ForegroundColor Yellow
    }
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "You can now connect to this Cloud Shell anytime by typing:" -ForegroundColor White
    Write-Host "  $funcName" -ForegroundColor Cyan
    Write-Host "  (or: cssh $shortcut)" -ForegroundColor Cyan
    Write-Host "  Note: Open a new PowerShell window (or run: . `$PROFILE) to use $funcName." -ForegroundColor DarkGray
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host ""
    Read-Host "Press Enter to exit..."
}

# ------------------------------------------------------------------------------
# 5. Alias Management Functions (Add, Remove, List)
# ------------------------------------------------------------------------------
function Add-CloudShellAlias {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Alias,

        [Parameter(Position = 1)]
        [string]$Email,

        [Parameter(ValueFromPipeline = $true)]
        [string]$ProbeOutput
    )

    # If called without arguments, launch interactive wizard
    if (-not $Alias -and -not $Email -and -not $ProbeOutput) {
        Start-CloudShellInteractiveLinker
        return
    }

    $parsed = ConvertFrom-CloudShellProbeText -Text $ProbeOutput
    if (-not $Email) { $Email = $parsed.email }
    $projectId = $parsed.projectId
    $linuxUser = $parsed.linuxUser
    $hostname = $parsed.hostname

    if (-not $Alias) {
        $Alias = Read-Host "Enter shortcut alias name (e.g. dev1, work)"
    }
    if (-not $Email) {
        $Email = Read-Host "Enter Google account email for [$Alias]"
    }

    $Alias = $Alias.Trim().ToLower()
    $Email = $Email.Trim()

    if (-not $Alias -or -not $Email) {
        Write-Error "Both Alias and Email must be provided."
        return
    }

    $map = Get-CloudShellStorage
    $map[$Alias] = @{
        email     = $Email
        projectId = $projectId
        linuxUser = $linuxUser
        hostname  = $hostname
        addedAt   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    }
    Save-CloudShellStorage -AliasesMap $map
    Sync-CloudShellSshConfig -Quiet

    $funcName = "cssh$Alias"
    Register-SingleCloudShellShortcut -ShortcutName $Alias -AliasKey $Alias

    Write-Host "[OK] Registered shortcuts: $funcName, csshphone$Alias -> $Email" -ForegroundColor Green
    Write-Host "[*] Connect anytime by typing: $funcName  (or: cssh $Alias / csshphone $Alias)" -ForegroundColor Cyan
}

function Remove-CloudShellAlias {
    param([Parameter(Mandatory = $true, Position = 0)][string]$Alias)
    $Alias = $Alias.Trim().ToLower()
    $map = Get-CloudShellStorage
    if ($map.ContainsKey($Alias)) {
        $entry = $map[$Alias]
        $email = if ($entry.email) { $entry.email } else { $entry }
        $map.Remove($Alias)
        Save-CloudShellStorage -AliasesMap $map
        Sync-CloudShellSshConfig -Quiet
        $funcName = "cssh$Alias"
        Remove-Item -Path "Function:global:$funcName" -Force -ErrorAction SilentlyContinue
        Remove-Item -Path "Function:global:csshphone$Alias" -Force -ErrorAction SilentlyContinue
        Write-Host "[OK] Removed shortcut [$Alias] ($email)." -ForegroundColor Green
    } else {
        Write-Warning "Alias [$Alias] not found in $aliasesFile."
    }
}

function Get-CloudShellAlias {
    $map = Get-CloudShellStorage
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "  Google Cloud Shell Configured Shortcuts" -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Cyan
    if ($map.Count -eq 0) {
        Write-Host "No shortcuts registered yet. Run 'Add-CloudShellAlias' or double-click Link-CloudShell.bat." -ForegroundColor Yellow
    } else {
        $rows = foreach ($k in $map.Keys) {
            $entry = $map[$k]
            $email = if ($entry.email) { $entry.email } else { $entry }
            $proj = if ($entry.projectId) { $entry.projectId } else { "-" }
            $cleanK = $k -replace '^(c?ssh)', ''
            if (-not $cleanK) { $cleanK = $k }
            [PSCustomObject]@{
                Shortcut       = "cssh$cleanK"
                PhoneShortcut  = "csshphone$cleanK"
                CommandAlias   = "cssh $k"
                GoogleAccount  = $email
                ProjectID      = $proj
            }
        }
        $rows | Format-Table -AutoSize
    }
    Write-Host "Tip: Double-click Link-CloudShell.bat to paste multi-line details and link new accounts." -ForegroundColor DarkGray
    Write-Host "==================================================================" -ForegroundColor Cyan
}

# ------------------------------------------------------------------------------
# 6. Phone ADB / Metro Bridge Helpers & Core Connection Engine (cssh / csshphone)
# ------------------------------------------------------------------------------
function Find-AdbExecutable {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) { return $cmd.Source }

    $candidates = @(
        "C:\androids\platform-tools\adb.exe",
        "C:\scrcpy-win32-v3.1\adb.exe",
        (Join-Path $HOME "scoop\shims\adb.exe"),
        (Join-Path $env:LOCALAPPDATA "platform-tools\adb.exe"),
        (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"),
        (Join-Path $HOME "AppData\Local\platform-tools\adb.exe")
    )
    foreach ($path in $candidates) {
        if ($path -and (Test-Path $path)) { return $path }
    }
    return $null
}

function Test-LocalTcpPortInUse {
    param([int]$Port = 8081)
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        $connected = $iar.AsyncWaitHandle.WaitOne(120, $false)
        if ($connected -and $client.Connected) {
            $client.EndConnect($iar)
            return $true
        }
        return $false
    } catch {
        return $false
    } finally {
        if ($client) { $client.Dispose() }
    }
}

function Find-ChromeExecutable {
    $candidates = @(
        "C:\Program Files\Google\Chrome\Application\chrome.exe",
        "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
        (Join-Path $env:LOCALAPPDATA "Google\Chrome\Application\chrome.exe")
    )
    foreach ($p in $candidates) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    $cmd = Get-Command chrome, chrome.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) { return $cmd.Source }
    return $null
}

function Test-ChromeCdpEndpoint {
    param([int]$Port)
    try {
        $req = [System.Net.HttpWebRequest]::Create("http://127.0.0.1:$Port/json/version")
        $req.Method = "GET"
        $req.Proxy = $null
        $req.Timeout = 700
        $req.ReadWriteTimeout = 700
        $resp = $req.GetResponse()
        try {
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
            $body = $reader.ReadToEnd()
            return ($body -match 'webSocketDebuggerUrl')
        } finally {
            $resp.Close()
        }
    } catch {
        return $false
    }
}

function Start-CloudShellChromeDebug {
    param([int]$Port = 9222)
    if (Test-ChromeCdpEndpoint -Port $Port) {
        Write-Host "[Chrome CDP] Debug browser already listening on 127.0.0.1:$Port" -ForegroundColor Green
        return $Port
    }
    $targetPort = $null
    for ($p = $Port; $p -le ($Port + 9); $p++) {
        if (-not (Test-LocalTcpPortInUse -Port $p)) {
            $targetPort = $p
            break
        }
    }
    if (-not $targetPort) {
        Write-Warning "All local Chrome debug ports $Port..$($Port + 9) are busy; pass -CdpPort with a free port."
        return 0
    }
    if ($targetPort -ne $Port) {
        Write-Host "[Chrome CDP] Local :$Port is held by another process; using fallback Windows :$targetPort" -ForegroundColor Yellow
    }
    $chromeExe = Find-ChromeExecutable
    if (-not $chromeExe) {
        Write-Warning "Chrome executable not found. Start Chrome manually with --remote-debugging-port=$targetPort --remote-debugging-address=127.0.0.1 --user-data-dir=C:\chrome-agent-profile"
        return 0
    }
    $profileDir = Join-Path (Join-Path $env:LOCALAPPDATA "CloudShell") "chrome-agent-profile"
    if (-not (Test-Path $profileDir)) { New-Item -ItemType Directory -Path $profileDir -Force | Out-Null }
    Start-Process -FilePath $chromeExe -ArgumentList @(
        "--remote-debugging-port=$targetPort",
        "--remote-debugging-address=127.0.0.1",
        "--user-data-dir=`"$profileDir`"",
        "--no-first-run",
        "--no-default-browser-check"
    ) | Out-Null
    for ($i = 0; $i -lt 25; $i++) {
        Start-Sleep -Milliseconds 250
        if (Test-ChromeCdpEndpoint -Port $targetPort) {
            Write-Host "[Chrome CDP] Launched isolated Chrome debug profile on 127.0.0.1:$targetPort" -ForegroundColor Green
            return $targetPort
        }
    }
    Write-Warning "Chrome launched but 127.0.0.1:$targetPort did not answer CDP yet; close any conflicting isolated debug Chrome window."
    return 0
}

function csshphone {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Target,

        [switch]$TunnelOnly,

        [switch]$SetupVault,

        [switch]$SyncGitHub,

        [switch]$SyncSshConfig,

        [switch]$Wake,

        [switch]$Phone,

        [switch]$NoMetro,

        [switch]$NoBrowser,

        [switch]$NoCdp,

        [switch]$NoCua,

        [switch]$ChromeDebug,

        [int]$MetroPort = 8081,

        [int]$BrowserPort = 9010,

        [int]$CdpPort = 9222,

        [int]$CuaPort = 19422,

        [switch]$List,

        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$ExtraArgs
    )
    if ($SyncSshConfig) {
        Sync-CloudShellSshConfig -QueryOnline
        return
    }
    if ($List -or (-not $Target)) {
        cssh -List
        return
    }
    cssh -Target $Target -ForcePhone -Phone:$Phone -NoMetro:$NoMetro -NoBrowser:$NoBrowser -NoCdp:$NoCdp -NoCua:$NoCua -ChromeDebug:$ChromeDebug -TunnelOnly:$TunnelOnly -SetupVault:$SetupVault -SyncGitHub:$SyncGitHub -Wake:$Wake -MetroPort $MetroPort -BrowserPort $BrowserPort -CdpPort $CdpPort -CuaPort $CuaPort @ExtraArgs
}

function cssh {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Target,

        [switch]$List,

        [switch]$NoPhone,

        [switch]$NoMetro,

        [switch]$NoBrowser,

        [switch]$NoCdp,

        [switch]$NoCua,

        [switch]$ChromeDebug,

        [switch]$ForcePhone,

        [switch]$Phone,

        [switch]$TunnelOnly,

        [switch]$SetupVault,

        [switch]$SyncGitHub,

        [switch]$SyncSshConfig,

        [switch]$Wake,

        [int]$MetroPort = 8081,

        [int]$BrowserPort = 9010,

        [int]$CdpPort = 9222,

        [int]$CuaPort = 19422,

        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$ExtraArgs
    )

    if ($SyncSshConfig) {
        Sync-CloudShellSshConfig -QueryOnline
        return
    }

    if ($List -or (-not $Target)) {
        Get-CloudShellAlias
        return
    }

    $map = Get-CloudShellStorage
    $lookupKey = $Target.Trim().ToLower()
    $cleanKey = $lookupKey -replace '^(c?ssh)', ''
    if (-not $cleanKey) { $cleanKey = $lookupKey }

    # Determine target email account & alias key
    $account = ""
    $resolvedAliasKey = ""
    if ($map.ContainsKey($cleanKey)) {
        $resolvedAliasKey = $cleanKey
        $entry = $map[$cleanKey]
        if ($entry -is [hashtable] -and $entry.ContainsKey("email")) {
            $account = $entry["email"]
        } elseif ($entry.email) {
            $account = $entry.email
        } else {
            $account = [string]$entry
        }
    } elseif ($map.ContainsKey($lookupKey)) {
        $resolvedAliasKey = $lookupKey
        $entry = $map[$lookupKey]
        if ($entry -is [hashtable] -and $entry.ContainsKey("email")) {
            $account = $entry["email"]
        } elseif ($entry.email) {
            $account = $entry.email
        } else {
            $account = [string]$entry
        }
    } elseif ($Target -like "*@*") {
        $account = $Target.Trim()
    } else {
        Write-Warning "Unknown alias: [$Target]"
        Get-CloudShellAlias
        Write-Host "To link this instance, double-click Link-CloudShell.bat or run Add-CloudShellAlias." -ForegroundColor Yellow
        return
    }

    # Pre-Flight Auth Verification
    $loggedAccounts = @(& gcloud auth list --format="value(account)" 2>$null)
    if ($loggedAccounts -notcontains $account) {
        Write-Host "==> Account [$account] needs OAuth authorization." -ForegroundColor Yellow
        Write-Host "==> Opening Google login in your browser. Please approve in browser..." -ForegroundColor Cyan
        & gcloud auth login $account
    }

    # Optional 1-command remote Cloud Shell vault bootstrap/update
    if ($SetupVault) {
        $script:LastVaultProvisionOk = $false
        Write-Host "==> Provisioning cloud-shell-vault & cloud-android-deploy on [$account]..." -ForegroundColor Cyan
        $vaultPayload = (@'
set -euo pipefail
export GIT_TERMINAL_PROMPT=0
VAULT_DIR="$HOME/cloud-shell-vault"
VAULT_URL="https://github.com/meabhisheksoni/cloud-shell-vault.git"
if [ -d "$VAULT_DIR/.git" ]; then
  git -C "$VAULT_DIR" remote set-url origin "$VAULT_URL" 2>/dev/null || true
  git -C "$VAULT_DIR" fetch origin main
  if git -C "$VAULT_DIR" merge-base --is-ancestor HEAD origin/main 2>/dev/null; then
    git -C "$VAULT_DIR" merge --ff-only origin/main
  elif [ -z "$(git -C "$VAULT_DIR" status --porcelain --untracked-files=no)" ]; then
    echo "Re-syncing rewritten public cloud-shell-vault history..."
    git -C "$VAULT_DIR" checkout -B main origin/main
  else
    echo "ERROR: Local modifications in $VAULT_DIR block automatic history sync. Commit or move them, then re-run -SetupVault."
    exit 1
  fi
else
  if ! git clone "$VAULT_URL" "$VAULT_DIR"; then
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
      gh repo clone meabhisheksoni/cloud-shell-vault "$VAULT_DIR"
    else
      echo "ERROR: Could not clone $VAULT_URL. Check network connectivity or run 'gh auth login'."
      exit 1
    fi
  fi
fi
bash "$VAULT_DIR/setup.sh"
'@) -replace "`r", ""
        $vaultB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($vaultPayload))
        & gcloud cloud-shell ssh --authorize-session --account="$account" --command="echo $vaultB64 | base64 -d | bash"
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Vault provisioning exited with code $LASTEXITCODE."
        } else {
            $script:LastVaultProvisionOk = $true
            if (Get-SavedGitHubToken) {
                Sync-CloudShellGitHubAuth -Account $account -AliasKey $resolvedAliasKey | Out-Null
            }
        }
        return
    }

    if ($SyncGitHub) {
        if (-not (Get-SavedGitHubToken)) {
            if (-not (Set-CloudShellGitHubAuth)) { return }
        }
        Sync-CloudShellGitHubAuth -Account $account -AliasKey $resolvedAliasKey | Out-Null
        return
    }

    if ($Wake) {
        $proxyPy = Sync-CloudShellProxyFile -SourceRoot $script:EngineRoot
        $pyInfo = Get-CloudSdkPythonInfo
        if (-not $proxyPy -or -not $pyInfo.python) {
            Write-Warning "Cloud SDK Python or cloudshell-proxy.py not found. Re-run Install-CloudShellProfile."
            return
        }
        Write-Host "==> Waking Cloud Shell [$account] & registering SSH key for OpenSSH / herdr-app..." -ForegroundColor Cyan
        $wakeOut = (& $pyInfo.python -S -u $proxyPy --wake --account $account --sdk-root $pyInfo.sdkRoot 2>&1)
        if ($LASTEXITCODE -ne 0) {
            Write-Warning ("Wake failed: " + ($wakeOut -join " "))
            return
        }
        Sync-CloudShellSshConfig -Quiet
        $sshHostAlias = if ($resolvedAliasKey) { "cssh" + ($resolvedAliasKey -replace '^(c?ssh)', '') } else { "cssh" }
        Write-Host "[OK] $wakeOut" -ForegroundColor Green
        Write-Host "[OK] Ready for herdr-app -> Add a machine ($sshHostAlias) or 'ssh $sshHostAlias'." -ForegroundColor Green
        return
    }

    if (-not $TunnelOnly) {
        $savedTok = Get-SavedGitHubToken
        if ($savedTok -and $resolvedAliasKey -and $map.ContainsKey($resolvedAliasKey)) {
            $curHash = Get-GitHubTokenFingerprint -Token $savedTok
            if ($map[$resolvedAliasKey].githubSyncedHash -ne $curHash) {
                Write-Host "==> Auto-syncing 1-time GitHub build auth to [$account]..." -ForegroundColor Cyan
                Sync-CloudShellGitHubAuth -Account $account -AliasKey $resolvedAliasKey | Out-Null
            }
        }
    }

    if ($Phone) {
        Start-PhoneReceiver -Background
    }

    $localCdpPort = $CdpPort
    if ($ChromeDebug -and (-not ($ExtraArgs -contains '--dry-run'))) {
        $launchedCdp = Start-CloudShellChromeDebug -Port $CdpPort
        if ($launchedCdp -gt 0) {
            $localCdpPort = $launchedCdp
        }
    }

    $gcloudArgs = @(
        "--authorize-session",
        "--account=$account",
        "--ssh-flag=-o", "--ssh-flag=ServerAliveInterval=15",
        "--ssh-flag=-o", "--ssh-flag=ServerAliveCountMax=4",
        "--ssh-flag=-o", "--ssh-flag=TCPKeepAlive=yes",
        "--ssh-flag=-o", "--ssh-flag=UserKnownHostsFile=/dev/null"
    )

    if (-not $NoCdp) {
        $cdpLive = Test-ChromeCdpEndpoint -Port $localCdpPort
        $cdpLocalBusyOther = (-not $cdpLive) -and (Test-LocalTcpPortInUse -Port $localCdpPort)
        if ($cdpLocalBusyOther) {
            Write-Host "[Chrome CDP] Skipped -R :$CdpPort (Windows :$localCdpPort held by non-Chrome listener; pass -ChromeDebug or -CdpPort)." -ForegroundColor Yellow
        } else {
            $gcloudArgs += @("--ssh-flag=-R", "--ssh-flag=127.0.0.1:${CdpPort}:127.0.0.1:${localCdpPort}")
            if ($cdpLive) {
                if ($localCdpPort -eq $CdpPort) {
                    Write-Host "[Chrome CDP] Reverse bridge Cloud Shell :$CdpPort -> PC Chrome :$localCdpPort (live)." -ForegroundColor Green
                } else {
                    Write-Host "[Chrome CDP] Reverse bridge Cloud Shell :$CdpPort -> PC Chrome :$localCdpPort (fallback local port live)." -ForegroundColor Green
                }
            } else {
                Write-Host "[Chrome CDP] Reverse bridge :$CdpPort armed (run with -ChromeDebug to launch local Chrome debug profile)." -ForegroundColor Cyan
            }
        }
    }

    if (-not $NoCua) {
        if (Test-LocalTcpPortInUse -Port $CuaPort) {
            $gcloudArgs += @("--ssh-flag=-R", "--ssh-flag=127.0.0.1:${CuaPort}:127.0.0.1:${CuaPort}")
            Write-Host "[Cua Windows] Reverse bridge Cloud Shell :$CuaPort -> PC Cua Driver :$CuaPort (live)." -ForegroundColor Green
        }
    }

    if (-not $NoBrowser) {
        if (-not (Test-LocalTcpPortInUse -Port $BrowserPort)) {
            $gcloudArgs += @("--ssh-flag=-L", "--ssh-flag=127.0.0.1:${BrowserPort}:127.0.0.1:${BrowserPort}")
            Write-Host "[BrowserMCP] Chrome Extension bridge :$BrowserPort ready (open fresh agy -> match 6-digit Allow)." -ForegroundColor Green
        } else {
            Write-Host "[BrowserMCP] skipped -L :$BrowserPort (already bound on Windows; close conflicting local browsermcp/tunnel or use -BrowserPort)." -ForegroundColor Yellow
        }
    }

    # Always arm ADB (:5037), Metro (:8081), and pc-install (:18999) when adb exists unless -NoPhone,
    # so plugging a USB debugging phone before or after starting cssh works immediately.
    if (-not $NoPhone) {
        $gcloudArgs += @("--ssh-flag=-R", "--ssh-flag=127.0.0.1:18999:127.0.0.1:18999")
        $adbExe = Find-AdbExecutable
        if ($adbExe) {
            & $adbExe start-server 2>$null | Out-Null
            $adbDevices = @(& $adbExe devices 2>$null | Where-Object { $_ -match '^\S+\s+device\b' })
            $gcloudArgs += @("--ssh-flag=-R", "--ssh-flag=127.0.0.1:5037:127.0.0.1:5037")

            $metroLabel = "Metro off (-NoMetro)"
            $localMetroPort = $null
            if (-not $NoMetro) {
                for ($p = $MetroPort; $p -le ($MetroPort + 9); $p++) {
                    if (-not (Test-LocalTcpPortInUse -Port $p)) {
                        $localMetroPort = $p
                        break
                    }
                }
                if ($localMetroPort) {
                    $gcloudArgs += @("--ssh-flag=-L", "--ssh-flag=127.0.0.1:${localMetroPort}:127.0.0.1:${MetroPort}")
                    if ($localMetroPort -eq $MetroPort) {
                        $metroLabel = "Metro :$MetroPort"
                    } else {
                        $metroLabel = "Metro PC:${localMetroPort}->CS:${MetroPort}"
                    }
                    if (($adbDevices.Count -gt 0) -and (-not ($ExtraArgs -contains '--dry-run'))) {
                        foreach ($line in $adbDevices) {
                            $serial = ($line -split '\s+')[0]
                            if ($serial) {
                                & $adbExe -s $serial reverse "tcp:${MetroPort}" "tcp:${localMetroPort}" 2>$null | Out-Null
                            }
                        }
                    }
                } else {
                    $metroLabel = "skipped -L :${MetroPort}..$($MetroPort + 9) (all busy)"
                }
            }

            if ($adbDevices.Count -gt 0) {
                $serials = ($adbDevices | ForEach-Object { ($_ -split '\s+')[0] }) -join ', '
                Write-Host "[Phone Bridge] ADB :5037 + $metroLabel + Receiver :18999 ready ($serials)." -ForegroundColor Green
            } else {
                $lateNote = if ($localMetroPort -and ($localMetroPort -ne $MetroPort)) { "; after plugging phone run: adb reverse tcp:$MetroPort tcp:$localMetroPort" } else { "" }
                Write-Host "[Phone Bridge] ADB :5037 + $metroLabel + Receiver :18999 armed (plug USB phone anytime${lateNote})." -ForegroundColor Green
            }
        } elseif ($ForcePhone -or $Phone) {
            Write-Warning "adb.exe not found on this Windows PC. Install Google platform-tools first (see FRESH_CLOUD_SHELL_GUIDE.md)."
        }
    }

    if ($TunnelOnly) {
        $gcloudArgs += "--command=sleep 3600"
        Write-Host "==> Starting background phone tunnel to Cloud Shell ($account) for 1 hour..." -ForegroundColor Cyan
    } else {
        Write-Host "==> Waking up & Connecting to Google Cloud Shell ($account)..." -ForegroundColor Cyan
    }

    if ($ExtraArgs) {
        $gcloudArgs += $ExtraArgs
    }

    & gcloud cloud-shell ssh @gcloudArgs
    $exitCode = $LASTEXITCODE

    if ($exitCode -eq 0) {
        Write-Host "==> Cloud Shell disconnected cleanly." -ForegroundColor Green
        Write-Host "==> Google Cloud will automatically shut down the VM after 20m idle timeout to freeze weekly quota." -ForegroundColor Cyan
    } else {
        Write-Host "==> Connection closed (Exit code: $exitCode)." -ForegroundColor Red
        Write-Host "==> If credentials expired, run: gcloud auth login $account" -ForegroundColor Yellow
    }
}

# ------------------------------------------------------------------------------
# 6b. Cloud Shell -> Local PC Phone APK Helpers (pc-receiver, pc-fetch, pc-sync-skill)
# ------------------------------------------------------------------------------
function Start-PhoneReceiver {
    [CmdletBinding()]
    param([switch]$Background)
    $script = Join-Path $HOME ".gemini\config\skills\pc-install\scripts\pc-phone-receiver.ps1"
    if (-not (Test-Path $script)) {
        Write-Warning "Receiver script not found at $script"
        return
    }

    if (Test-LocalTcpPortInUse -Port 18999) {
        Write-Host "[OK] PC Phone APK Receiver is already listening on 127.0.0.1:18999" -ForegroundColor Green
        return
    }

    if ($Background) {
        $shellExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
        Start-Process -FilePath $shellExe -ArgumentList "-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$script`"" -WindowStyle Minimized
        Write-Host "[OK] Started PC Phone APK Receiver in minimized window (127.0.0.1:18999)." -ForegroundColor Green
    } else {
        & $script
    }
}

function pc-receiver {
    [CmdletBinding()]
    param([switch]$Background)
    Start-PhoneReceiver -Background:$Background
}

function pc-fetch {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string]$Repo = "",
        [switch]$FromActions,
        [string]$PkgName = ""
    )
    $script = Join-Path $HOME ".gemini\config\skills\pc-install\scripts\pc-fetch-install.ps1"
    if (-not (Test-Path $script)) {
        Write-Warning "Optional pc-install script not found at $script"
        return
    }
    & $script -Repo $Repo -FromActions:$FromActions -PkgName $PkgName
}

function pc-sync-skill {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string]$Target = "",
        [switch]$InstallAgyCli
    )
    if (-not $Target) {
        $map = Get-CloudShellStorage
        $Target = $map.Keys | Sort-Object | Select-Object -First 1
        if (-not $Target) {
            Write-Warning "No saved Cloud Shell aliases found. Run Link-CloudShell.bat or Add-CloudShellAlias -Alias work -Email you@example.com first."
            return
        }
    }
    $script = Join-Path $HOME ".gemini\config\skills\pc-install\scripts\sync-skill-to-cloudshell.ps1"
    if (-not (Test-Path $script)) {
        Write-Warning "Optional pc-install script not found at $script"
        return
    }
    & $script -Target $Target -InstallAgyCli:$InstallAgyCli
}

# ------------------------------------------------------------------------------
# 6c. OpenSSH Config & WebSocket Proxy Bridge Sync (herdr-app / VS Code / Zed)
# ------------------------------------------------------------------------------
function Write-Utf8NoBomFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $parent = Split-Path -Parent $Path
    if ($parent -and (-not (Test-Path $parent))) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $normalized = ($Content -replace "`r`n", "`n") -replace "`r", "`n"
    [System.IO.File]::WriteAllText($Path, $normalized, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-CloudSdkPythonInfo {
    $sdkRoot = ""
    $gcloudCmd = Get-Command gcloud -ErrorAction SilentlyContinue
    if ($env:CLOUDSDK_ROOT_DIR -and (Test-Path (Join-Path $env:CLOUDSDK_ROOT_DIR "lib"))) {
        $sdkRoot = $env:CLOUDSDK_ROOT_DIR
    } elseif (Test-Path "$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk\lib") {
        $sdkRoot = "$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdk"
    } elseif ($gcloudCmd -and $gcloudCmd.Source) {
        $candidate = Split-Path -Parent (Split-Path -Parent $gcloudCmd.Source)
        if (Test-Path (Join-Path $candidate "lib")) { $sdkRoot = $candidate }
    }

    $pyExe = ""
    if ($sdkRoot) {
        $bundled = Join-Path $sdkRoot "platform\bundledpython\python.exe"
        if (Test-Path $bundled) { $pyExe = $bundled }
    }
    if (-not $pyExe -and $env:CLOUDSDK_PYTHON -and (Test-Path $env:CLOUDSDK_PYTHON)) {
        $pyExe = $env:CLOUDSDK_PYTHON
    }
    if (-not $pyExe) {
        $sysPy = Get-Command python, python3 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($sysPy) { $pyExe = $sysPy.Source }
    }
    return @{ python = $pyExe; sdkRoot = $sdkRoot }
}

function Sync-CloudShellProxyFile {
    param([string]$SourceRoot = "")
    $permDir = Join-Path $HOME ".cloudshell"
    if (-not (Test-Path $permDir)) { New-Item -ItemType Directory -Path $permDir -Force | Out-Null }
    $dst = Join-Path $permDir "cloudshell-proxy.py"

    $candidates = @()
    if ($SourceRoot) { $candidates += (Join-Path $SourceRoot "cloudshell-proxy.py") }
    if ($script:EngineRoot) { $candidates += (Join-Path $script:EngineRoot "cloudshell-proxy.py") }

    foreach ($src in $candidates) {
        if ($src -and (Test-Path $src) -and ($src -ne $dst)) {
            try {
                $copyNeeded = (-not (Test-Path $dst)) -or ((Get-FileHash -Path $src -Algorithm SHA256).Hash -ne (Get-FileHash -Path $dst -Algorithm SHA256).Hash)
                if ($copyNeeded) {
                    Copy-Item -Path $src -Destination $dst -Force
                }
            } catch {}
            break
        }
    }
    if (Test-Path $dst) { return $dst }
    return $null
}

function Resolve-CloudShellLinuxUser {
    param(
        [string]$StoredUser,
        [string]$Email,
        [hashtable]$PyInfo,
        [string]$ProxyScript,
        [switch]$QueryOnline
    )
    if ($StoredUser -and $StoredUser.Trim()) {
        return @{ user = $StoredUser.Trim(); fromApi = $false }
    }
    if ($QueryOnline -and $Email -and $ProxyScript -and $PyInfo.python) {
        try {
            $res = (& $PyInfo.python -S -u $ProxyScript --resolve-user --account $Email --sdk-root $PyInfo.sdkRoot 2>$null | Select-Object -First 1)
            if ($LASTEXITCODE -eq 0 -and $res -and $res.Trim()) {
                return @{ user = $res.Trim(); fromApi = $true }
            }
        } catch {}
    }
    if ($Email -and $Email.Contains("@")) {
        $localPart = ($Email.Split("@")[0].ToLower() -replace '[^a-z0-9_]', '')
        if ($localPart) { return @{ user = $localPart; fromApi = $false } }
    }
    return @{ user = "user"; fromApi = $false }
}

function Sync-CloudShellSshConfig {
    [CmdletBinding()]
    param(
        [switch]$QueryOnline,
        [switch]$Quiet
    )

    $sshDir = Join-Path $HOME ".ssh"
    if (-not (Test-Path $sshDir)) { New-Item -ItemType Directory -Path $sshDir -Force | Out-Null }

    $proxyPath = Sync-CloudShellProxyFile -SourceRoot $script:EngineRoot
    $pyInfo = Get-CloudSdkPythonInfo
    if (-not $proxyPath -or -not $pyInfo.python) {
        if (-not $Quiet) {
            Write-Warning "Skipping SSH ProxyCommand sync: missing cloudshell-proxy.py or Cloud SDK Python."
        }
        return
    }

    $map = Get-CloudShellStorage
    $mapDirty = $false
    $identityFile = Join-Path $sshDir "google_compute_engine"
    $hostsFile = Join-Path $sshDir "cloudshell_hosts.conf"

    $lines = @(
        "# Managed automatically by cloudshell-ssh.ps1 (do not edit manually)",
        "# Enables OpenSSH, herdr-app (Add a machine -> From your ssh config), VS Code & Cursor.",
        ""
    )

    foreach ($k in @($map.Keys | Sort-Object)) {
        $entry = $map[$k]
        $email = if ($entry.email) { [string]$entry.email } else { [string]$entry }
        if (-not $email) { continue }

        $cleanKey = $k -replace '^(c?ssh)', ''
        if (-not $cleanKey) { $cleanKey = $k }
        $hostAlias = "cssh$cleanKey"

        $storedUser = if ($entry -is [hashtable] -and $entry.linuxUser) { [string]$entry.linuxUser } else { "" }
        $resolved = Resolve-CloudShellLinuxUser -StoredUser $storedUser -Email $email -PyInfo $pyInfo -ProxyScript $proxyPath -QueryOnline:$QueryOnline
        $linuxUser = $resolved.user
        if ($resolved.fromApi -and ($entry -is [hashtable]) -and (-not $storedUser)) {
            $entry.linuxUser = $linuxUser
            $mapDirty = $true
        }

        $proxyCmd = "`"$($pyInfo.python)`" -S -u `"$proxyPath`" --account $email"
        if ($pyInfo.sdkRoot) {
            $proxyCmd += " --sdk-root `"$($pyInfo.sdkRoot)`""
        }

        $lines += "Host $hostAlias"
        $lines += "    User $linuxUser"
        $lines += "    HostName cs-$cleanKey.cloudshell.local"
        $lines += "    IdentityFile `"$identityFile`""
        $lines += "    IdentitiesOnly yes"
        $lines += "    PreferredAuthentications publickey,password"
        $lines += "    StrictHostKeyChecking no"
        $lines += "    UserKnownHostsFile /dev/null"
        $lines += "    BatchMode yes"
        $lines += "    ClearAllForwardings yes"
        $lines += "    ServerAliveInterval 15"
        $lines += "    ServerAliveCountMax 4"
        $lines += "    ProxyCommand $proxyCmd"
        $lines += ""
    }

    if ($mapDirty) {
        Save-CloudShellStorage -AliasesMap $map
    }

    Write-Utf8NoBomFile -Path $hostsFile -Content ($lines -join "`n")

    $sshConfigFile = Join-Path $sshDir "config"
    $existingCfg = if (Test-Path $sshConfigFile) { [System.IO.File]::ReadAllText($sshConfigFile) } else { "" }
    $includeLine = "Include cloudshell_hosts.conf"
    if ($existingCfg -notmatch '(?mi)^\s*Include\s+["'']?cloudshell_hosts\.conf["'']?\s*$') {
        $newCfg = if ($existingCfg.Trim().Length -gt 0) {
            "$includeLine`n`n" + $existingCfg.TrimStart("`r", "`n", [char]0xFEFF)
        } else {
            "$includeLine`n"
        }
        Write-Utf8NoBomFile -Path $sshConfigFile -Content $newCfg
        if (-not $Quiet) {
            Write-Host "  [+] Added '$includeLine' at top of ~/.ssh/config (BOM-free UTF-8)" -ForegroundColor Green
        }
    } elseif ($existingCfg.Length -gt 0 -and [int]$existingCfg[0] -eq 0xFEFF) {
        Write-Utf8NoBomFile -Path $sshConfigFile -Content $existingCfg.TrimStart([char]0xFEFF)
    }

    if (-not $Quiet) {
        Write-Host "  [+] Synced $($map.Count) Cloud Shell host(s) into $hostsFile (ready for herdr-app)." -ForegroundColor Green
    }
}

# ------------------------------------------------------------------------------
# 7. Profile Auto-Installer (Install-CloudShellProfile)
# ------------------------------------------------------------------------------
function Install-CloudShellProfile {
    [CmdletBinding()]
    param()

    Write-Host "==> Installing Google Cloud Shell Native SSH Engine into Windows Profiles..." -ForegroundColor Cyan

    # 1. Enforce native OpenSSH & Bypass legacy PuTTY
    try {
        & gcloud config set ssh/putty_force_connect False 2>$null
        Write-Host "  [+] PuTTY bypass enforced (ssh/putty_force_connect False)." -ForegroundColor Green
    } catch {
        Write-Warning "Could not set gcloud config. Ensure Google Cloud SDK is installed."
    }

    # 2. Client-side ~/.ssh/config keepalive
    $sshDir = Join-Path $HOME ".ssh"
    $sshConfigFile = Join-Path $sshDir "config"
    if (-not (Test-Path $sshDir)) { New-Item -ItemType Directory -Path $sshDir -Force | Out-Null }

    $sshKeepAliveBlock = "`n# Google Cloud Shell Keep-Alive Engine`nHost localhost 127.0.0.1`n    ServerAliveInterval 15`n    ServerAliveCountMax 4`n    TCPKeepAlive yes`n    StrictHostKeyChecking no`n    UserKnownHostsFile /dev/null`n"

    $existingSshConfig = ""
    if (Test-Path $sshConfigFile) {
        $existingSshConfig = [System.IO.File]::ReadAllText($sshConfigFile)
    }
    if ($existingSshConfig -notmatch "Host localhost 127\.0\.0\.1") {
        $updatedCfg = if ($existingSshConfig) { $existingSshConfig.TrimEnd("`r", "`n") + "`n" + $sshKeepAliveBlock.TrimStart("`n") } else { $sshKeepAliveBlock.TrimStart("`n") }
        Write-Utf8NoBomFile -Path $sshConfigFile -Content $updatedCfg
        Write-Host "  [+] Injected keep-alive configuration into ~/.ssh/config" -ForegroundColor Green
    } else {
        Write-Host "  [+] Keep-alive configuration already present in ~/.ssh/config" -ForegroundColor Green
    }

    # 3. Permanent storage directory for script + OpenSSH ProxyCommand bridge
    $permanentDir = Join-Path $HOME ".cloudshell"
    if (-not (Test-Path $permanentDir)) { New-Item -ItemType Directory -Path $permanentDir -Force | Out-Null }
    $permanentScript = Join-Path $permanentDir "cloudshell-ssh.ps1"

    $currentScript = if ($script:EngineRoot) { Join-Path $script:EngineRoot "cloudshell-ssh.ps1" } else { "" }
    if ($currentScript -and (Test-Path $currentScript) -and ($currentScript -ne $permanentScript)) {
        Copy-Item -Path $currentScript -Destination $permanentScript -Force
        Write-Host "  [+] Installed helper script to: $permanentScript" -ForegroundColor Green
    }
    $installedProxy = Sync-CloudShellProxyFile -SourceRoot $script:EngineRoot
    if ($installedProxy) {
        Write-Host "  [+] Installed OpenSSH WebSocket bridge to: $installedProxy" -ForegroundColor Green
    }

    # 4. Dual-Profile Injection (PS7 and Windows PowerShell 5.1)
    $profiles = @(
        (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "PowerShell\Microsoft.PowerShell_profile.ps1"),
        (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "WindowsPowerShell\Microsoft.PowerShell_profile.ps1")
    )

    $profileInjection = "`n# ==============================================================================`n# Google Cloud Shell Native SSH Engine`n# ==============================================================================`nif (Test-Path `"$permanentScript`") {`n    . `"$permanentScript`"`n}`n"

    foreach ($p in $profiles) {
        $parentDir = Split-Path -Parent $p
        if (-not (Test-Path $parentDir)) { New-Item -ItemType Directory -Path $parentDir -Force | Out-Null }

        $content = ""
        if (Test-Path $p) {
            $content = Get-Content -Path $p -Raw
        }
        if ($content -notmatch "cloudshell-ssh\.ps1") {
            Add-Content -Path $p -Value $profileInjection -Encoding UTF8
            Write-Host "  [+] Injected launcher into profile: $p" -ForegroundColor Green
        } else {
            Write-Host "  [+] Profile already configured: $p" -ForegroundColor Green
        }
    }

    # Generate BOM-free OpenSSH host entries & register shortcuts immediately
    Sync-CloudShellSshConfig
    Register-CloudShellDynamicShortcuts
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host "[OK] INSTALLATION COMPLETE! Google Cloud Shell SSH shortcuts are active." -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Green
    Get-CloudShellAlias
}

# ------------------------------------------------------------------------------
# 8. Execution Mode Routing
# ------------------------------------------------------------------------------
# Always register dynamic functions when script is loaded/dot-sourced
Register-CloudShellDynamicShortcuts

if ($Install) {
    Install-CloudShellProfile
} elseif ($Interactive) {
    Start-CloudShellInteractiveLinker
} elseif ($SyncSshConfig) {
    Sync-CloudShellSshConfig -QueryOnline
} elseif ($SetupGitHub) {
    Set-CloudShellGitHubAuth -Force -SyncAll:$SyncGitHub
} elseif ($SyncGitHub) {
    if ($Connect) {
        cssh -Target $Connect -SyncGitHub
    } else {
        Set-CloudShellGitHubAuth -SyncAll
    }
} elseif ($List) {
    Get-CloudShellAlias
} elseif ($Connect) {
    cssh -Target $Connect -Wake:$Wake -ChromeDebug:$ChromeDebug
}
