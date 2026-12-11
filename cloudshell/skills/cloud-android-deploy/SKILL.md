---
name: cloud-android-deploy
description: >-
  Anti-fragile protocol for developing React Native and native Android/Kotlin apps inside Google Cloud Shell
  (4.8 GB /home) with 4-Layer Hybrid Compilation (Cloud Shell /tmp Metro 1-2s live reload, 4-core GitHub Codespaces
  30-90s uncommitted APK sprints, GitHub Actions CI fallback/releases) and 100% zero-tap ADB install & auto-launch
  to a physical Android phone via Windows/Linux dual SSH tunneling (-R 5037 and -L 8081). Activate whenever the user
  asks to build, test, or auto-install an Android or React Native APK from Cloud Shell to a physical phone.
---

# 📱 CLOUD-TO-PHONE ZERO-TAP ANDROID PROTOCOL (`cloud-android-deploy`)
### *(4-Layer Hybrid Build Router × `/tmp` Metro Fast Refresh × Dual SSH Tunnel `-R 5037` / `-L 8081` × Zero-Tap ADB)*

---

## 🎯 CORE AXIOM & DIVISION OF LABOR

The user runs Antigravity inside **Google Cloud Shell (Linux, `4.8 GB` `/home`, `~29 GB` ephemeral `/tmp`, `7.8 GB` RAM, `0 B` Swap)** because their **local PC has low compute** (often **Windows PowerShell** with a physical Android phone plugged in via USB).

- **User does at most 1–2 tiny actions** (plug USB phone once + run the generated 1-line local tunnel command).
- **Agent does 95%+ of the work autonomously** (`/tmp` scaffolding & `node_modules` isolation, `tsc` + `jest`, Codespaces / GitHub Actions builds, keystore parity, Metro on `:8081`, `:5037` tunnel check, `adb reverse`, zero-tap `adb install -r -d -g`, `am start`, and `logcat` verification).
- **Never tell the user to manually click/tap an `.apk` in a browser** unless they explicitly request non-ADB sharing.

---

## 🚫 7 MANDATORY ANTI-FRAGILE PROHIBITIONS (LEARNED FROM REAL FAILURES)

Never repeat these exact failure modes from live Cloud Shell + Windows + Android debugging:

1. **NEVER Assume the Local PC Is Linux:**
   - Cloud Shell is Linux, **NOT** the user's local PC. The local PC is frequently **Windows PowerShell** (`PS C:\...>`).
   - Verify the user's local OS before giving client commands. Never send bash `curl -o /tmp/...`, `unzip`, `export PATH=...`, `&&` (fails on Windows PowerShell 5.1), or `\` line continuations to PowerShell.
2. **NEVER Use `gcloud compute ssh` Passthrough (`-- -N`) with `gcloud cloud-shell ssh`:**
   - `gcloud cloud-shell ssh` rejects `-- -N -R ...` with `unrecognized arguments`.
   - Always pass each SSH flag token separately via `--ssh-flag` and bypass `known_hosts` on `localhost` (`UserKnownHostsFile=/dev/null` — otherwise switching between Cloud Shell accounts triggers a silent host-key mismatch under `LogLevel=QUIET` that disables all `-L` and `-R` port forwarding!):
     `--ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null" --ssh-flag="-R" --ssh-flag="127.0.0.1:5037:127.0.0.1:5037" --ssh-flag="-L" --ssh-flag="127.0.0.1:8081:127.0.0.1:8081"`
   - **Use `--command="sleep 3600"` instead of `-N`**, and **never include `;` or `&&` inside `--command`** (`ssh.py` runs `command.split(' ')`, which causes `echo` to swallow `;` and exit immediately!). Clean `--command="sleep 3600"` works identically on **both** Windows PuTTY (`plink.exe`) and OpenSSH (`ssh`).
3. **NEVER Omit `--account=<cloud-shell-email>` in Local Tunnel Commands:**
   - Users often hold 3–14 rotating Google accounts across `gcloud auth list` and `agy`. Without `--account=<email>`, the local tunnel silently connects to the **wrong** account's Cloud Shell VM (`Listening on local port ...` succeeds locally while `sshd` on *this* VM sees nothing!).
   - Always run `gcloud config get-value account` inside Cloud Shell first and hardcode `--account=<exact-email>`.
4. **NEVER Invoke `adb` in Cloud Shell Before `:5037` Is Listening, and NEVER Bind IPv6 `localhost`:**
   - Cloud Shell disables IPv6 loopback `::1` (`Cannot assign requested address`). Always bind **`127.0.0.1`** explicitly (`127.0.0.1:5037:127.0.0.1:5037`, `127.0.0.1:8081:127.0.0.1:8081`).
   - Calling `adb devices` when nothing listens on `127.0.0.1:5037` auto-spawns a rogue local Cloud Shell `adb` daemon on `:5037`, which **blocks** the incoming SSH `-R 5037` tunnel! Always guard with `(echo > /dev/tcp/127.0.0.1/5037) 2>/dev/null` first (and run `adb kill-server` if a local daemon was started by mistake).
5. **NEVER Trust Default `/usr/bin/node` Over NVM or Skip Pre-Push `tsc`/Tests:**
   - Cloud Shell may put older `/usr/bin/node` (e.g. `v18`) ahead of `/usr/local/nvm/versions/node/v26.*/bin`. Always prepend NVM's `bin` to `PATH` and run `npx tsc --noEmit` + `npm test` inside `/tmp` before triggering remote APK builds (catches API drift like RN `0.88` removing `StatusBar.backgroundColor`).
6. **NEVER Use Deprecated `android-actions/setup-android@v3` or Guess SDK Package Names:**
   - `setup-android@v3` fails on `cmdline-tools/16.0` (`package 'tools' not found`). Also Android 37 is packaged as **`platforms;android-37.0`** (not `android-37`).
   - Always resolve `$ANDROID_HOME/cmdline-tools/*/bin/sdkmanager` dynamically on `ubuntu-latest` and match versions declared in `android/build.gradle`.
7. **NEVER Let `node_modules`, `.gradle`, `android-sdk`, or `.apk` Touch `/home`:**
   - Keep `/home/<user>/<project>` to clean source + lockfile + CI/scripts (`< 5 MB`). Put `node_modules`, Metro caches, `platform-tools`, and downloaded APKs strictly under `/tmp/`.
8. **NEVER Collide Multi-App Package Names, Repos, or Metro `:8081` Across Concurrent Cloud Shells:**
   - **Unique `applicationId` & GitHub Repo:** Every new app (Kotlin or React Native) MUST declare its own unique `applicationId` (e.g., `com.rncalculator`, `com.kotlintimer`, **never** reuse `com.rnminimaltest`) and its own GitHub repository (or branch) so concurrent Cloud Shells never overwrite each other on the phone or GitHub.
   - **Standalone vs. Live Metro:** Use Layer 1 (Metro `:8081`) only for active live JS editing on one RN app at a time. Whenever deploying multiple RN apps to live side-by-side on the phone (e.g., `5` RN + `5` Kotlin apps), compile **Standalone APKs (`assembleRelease`, debug-signed)** so JS is bundled inside the APK with zero dependency on Windows `:8081` (`NO_LAUNCH=1` skips stealing foreground focus during batch installs).
   - **Multi-Session Windows Tunnel:** Kotlin/non-RN tabs should pass `-NoMetro` (`cssh dev1 -NoMetro`), or rely on `cloudshell-ssh.ps1` auto-remapping fallback local ports (`8082..8090` -> Cloud Shell `8081` + `adb reverse tcp:8081 tcp:<localPort>`).

---

## ⚡ PHASE 0: MANDATORY PRE-FLIGHT PROBE & FAIL-CLOSED AUTH GATE (RUN FIRST)

Run inside Cloud Shell before generating code, scripts, or triggering any APK build:
```bash
echo "Cloud Shell Account: $(gcloud config get-value account 2>/dev/null)"
echo "GitHub Auth:"; gh auth status 2>&1 || true
echo "Repo Visibility:"; gh repo view --json isPrivate --jq '.isPrivate' 2>/dev/null || echo "unknown"
echo "Node Paths:"; which -a node; ls -d /usr/local/nvm/versions/node/*/bin 2>/dev/null || true
echo "Ports 5037/8081:"; ss -tln | grep -E ':5037 |:8081 ' || echo "5037/8081 free"
bash ~/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh
```

> **HARD STOP RULE (`Never Crash Cloud Shell at 100% CPU`):**
> If `gh auth status` fails (`non-zero exit`) when the user asks to compile/install an Android or React Native APK:
> 1. **STOP IMMEDIATELY** before attempting any Gradle/APK build. **NEVER** fall back to running `./gradlew assembleDebug`, `./gradlew assembleRelease`, or NDK/CMake compilation inside Cloud Shell `/tmp` (`2` vCPU / `0 B` Swap will pin at `100%` CPU and crash the VM).
> 2. Tell the user clearly why (`Cloud Shell only has 2 vCPU and 0 B Swap; GitHub Actions provides 4 vCPU / 16 GB RAM free without a credit card or phone SMS`), and give them the two exact fixes:
>    - **Permanent 1-time PC setup (recommended — auto-syncs across ALL future Cloud Shells):** Double-click `Link-CloudShell.bat` on Windows PC and choose `[2] Setup / Sync 1-Time GitHub Build Auto-Auth` (`or run: cssh <alias> -SyncGitHub`).
>    - **Or quick 1-shot in this terminal:** Run `gh auth login -h github.com -p https -w -s repo,workflow,codespace` once here.

---

## 🧭 PHASE 1: THE 4-LAYER HYBRID BUILD ROUTER (FASTEST VIEW + MAX MONTHLY BUILDS)

Read `references/CODESPACES_VS_ACTIONS_AUDIT.md` for full math. Route every verification and build automatically using `resource_probe.sh`, `cloud_verify.sh`, and repo visibility:

0. **Admission-Controlled Verification Gate (`scripts/cloud_verify.sh` + `~/.local/bin/cs-heavy-guard`):**
   - **NEVER** spawn raw concurrent `npm test`, `npx jest`, `vitest`, or `./gradlew test*` across parallel Herdr/terminal sessions inside one `2`-vCPU / `0 B`-Swap Cloud Shell (`~/.local/bin/cs-heavy-guard` intercepts direct `npm`/`npx`/`jest`/`vitest` test calls automatically).
   - Always run `bash ~/.gemini/config/skills/cloud-android-deploy/scripts/cloud_verify.sh <project_dir>`. It checks instantaneous `/proc/stat` CPU %, `load1 / nproc`, active `HEAVY_PROCS`, `MemAvailable`, and `flock`:
     - Runs React Native `tsc` + single-worker `jest` (`--runInBand`, `NODE_OPTIONS=--max-old-space-size=1024`) inside `/tmp` ONLY when `GREEN` and `HEAVY_PROCS == 0` and `CPU_PCT < 80%`.
     - Automatically offloads immediately to GitHub Actions (auto-detecting `ci-verify.yml`, `android-apk.yml`, `android-release.yml`, `ci.yml`, or `workflow_dispatch` YAML, and passing `-f test_only=true` cleanly when declared) whenever `HEAVY_PROCS >= 1`, live CPU `>= 80%`, `RES_STATUS = RED`, `AMBER + load >= cores`, lock is contended `>5s`, or the project is pure Kotlin/Gradle.
1. **Layer 1 — React Native JS / TS / UI Changes (`1–2 seconds`, `∞` edits, `0` GitHub quota):**
   - Run `scripts/start_metro.sh <project_dir>` in Cloud Shell (`/tmp` `node_modules` + 1-sec sync watcher) and verify `curl -fsS http://localhost:8081/status` returns `packager-status:running`.
   - Ensure the dual SSH tunnel forwards **both** `-R 127.0.0.1:5037:127.0.0.1:5037` AND `-L 127.0.0.1:8081:127.0.0.1:8081` (because `adb reverse tcp:8081 tcp:8081` sends phone `:8081` traffic to the local PC's `:8081`, which `-L 8081` pipes straight to Cloud Shell Metro `:8081`).
2. **Layer 2 — Private Repo Rapid Uncommitted Native / Kotlin / C++ Sprints (`~30–90 sec`):**
   - Check `gh repo view --json isPrivate` and `gh auth status`:
     - **Public repo (`isPrivate == false`):** Prefer **Layer 3 (GitHub Actions)** by default (`4 vCPU / 16 GB RAM`, unlimited free minutes, pre-installed Android SDK) instead of burning scarce Codespaces quota.
     - **Private repo (`isPrivate == true`) with `codespace` scope:** Use `scripts/codespace_build_deploy.sh <project_dir> auto <pkg_name>` (`4` cores, `16 GB RAM`, auto-bootstraps Java `17` + Android SDK on first run, uploads uncommitted `tar`, preserves `debug.keystore` parity, copies raw `.apk`, and runs `gh codespace stop` immediately on exit). Delete the Codespace (`gh codespace delete`) between coding sprints so `32 GB` block storage never burns `15 GB-month` free cap!
3. **Layer 3 — Public Unlimited CI, Release Builds & Overflow (`4` CPU / `16 GB` Public Unlimited; `2,000 min/mo` Private):**
   - Use **GitHub Actions** (`assets/android-apk.yml`) on `main` pushes or whenever Codespaces scope/quota is absent or repo is public.
   - `android-apk.yml` already runs JS/TS checks (`tsc`, `jest`), Kotlin unit tests (`testDebugUnitTest`), `concurrency` cancellation, pre-installed `/usr/local/lib/android/sdk`, `gradle/actions/setup-gradle@v4` (`10 GB` cache), and `retention-days: 2`.
4. **Layer 4 — Never Run Unbounded Local Cloud Shell Gradle/Node Storms:**
   - Cloud Shell has only `2` vCPU (`1` physical core) / `7.8 GB RAM` / `0 B` Swap and wipes `/tmp` after ~40 min idle; route heavy builds and Kotlin tests to Actions or Codespaces and let `cloud_verify.sh` enforce CPU/RAM safety.

---

## 🔌 PHASE 2: ZERO-TAP PHONE DEPLOYMENT CONTRACT

1. **Generate the exact 1-line Local PC Tunnel Command** using the exact Cloud Shell email from Phase 0:
   - **Windows PowerShell (do NOT use `\` or `&&`):**
     ```powershell
     adb start-server; gcloud cloud-shell ssh --account=<CLOUD_SHELL_EMAIL> --command="sleep 3600" --ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null" --ssh-flag="-R" --ssh-flag="127.0.0.1:5037:127.0.0.1:5037" --ssh-flag="-L" --ssh-flag="127.0.0.1:8081:127.0.0.1:8081"
     ```
   - **Linux / macOS Local PC:**
     ```bash
     adb start-server && gcloud cloud-shell ssh --account=<CLOUD_SHELL_EMAIL> --command="sleep 3600" --ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null" --ssh-flag="-R" --ssh-flag="127.0.0.1:5037:127.0.0.1:5037" --ssh-flag="-L" --ssh-flag="127.0.0.1:8081:127.0.0.1:8081"
     ```
2. **Once port `5037` is live**, execute `scripts/deploy_phone.sh` inside Cloud Shell:
   - Downloads Google `platform-tools-latest-linux.zip` (`adb`) to `/tmp/platform-tools` (`0 MB` in `/home`).
   - Checks `(echo > /dev/tcp/127.0.0.1/5037) 2>/dev/null` before running `adb`.
   - Runs `adb reverse tcp:8081 tcp:8081`.
   - Runs `adb install -r -d -g <apk>`.
   - Runs `adb shell am force-stop <pkg>` && `adb shell am start -n <pkg>/<activity>`.
   - Verifies running PID (`adb shell pidof <pkg>`) and `adb logcat -d -s ReactNativeJS:V AndroidRuntime:E`.

---

## 📁 BUNDLED RESOURCES
- `scripts/cloud_verify.sh` — CPU/RAM admission-controlled test runner & GitHub Actions auto-offload gate
- `scripts/deploy_phone.sh` — Zero-tap ADB installer & launcher with `:5037` tunnel guard
- `scripts/start_metro.sh` — `/tmp`-isolated React Native Metro server + 1s `/home` sync watcher
- `scripts/codespace_build_deploy.sh` — Auto-provisioned 4-core Codespace `tar` build + auto `gh codespace stop` + zero-tap phone deploy
- `assets/android-apk.yml` — Hardened GitHub Actions React Native APK workflow
- `references/CODESPACES_VS_ACTIONS_AUDIT.md` — Deep quantitative audit of Hybrid vs. Only-Codespaces vs. Only-Actions
- `references/FRESH_CLOUD_SHELL_GUIDE.md` — Complete fresh PC + fresh Cloud Shell zero-friction onboarding SOP
