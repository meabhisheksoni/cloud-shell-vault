<!-- >>> HERDR-CASE3-CORE-RULES >>> -->
# 🥔 MANDATORY CORE PROTOCOL: Pstack Potato Mode & Andrej Karpathy Engineering Discipline

## 🚨 PERMANENT LAW: Mandatory Thinking, Architecture, Feature, Bug-Fix & Audit Framework

Whenever thinking about any file, planning any feature, designing architecture, investigating or fixing bugs, or conducting code audits ("kuch bhi audit ya soch rahe ho"), you MUST ALWAYS strictly invoke and adhere to both:
1. **Pstack Potato Mode (`poteto-mode`)** (`pstack-potato-mode` skill)
2. **Andrej Karpathy Coding Agent Skills & Guidelines** (`andrej-karpathy-skills` skill)

---

### A. Pstack Potato Mode (`poteto-mode`) — Core Operational Commandments
Created by Lauren Tan (@poteto, xAI / React / Cursor core):

1. **State Goal & Minimal Path Upfront**:
   - In your first message on a task, tell the user in your own words: their goal, the exact problem being solved, and the smallest diff expected to meet it.
   - If empirical evidence contradicts what was asked, present the proof and halt.
2. **No Speculative Questions (Classify Before Asking)**:
   - If the answer to a fork is a fact you could observe by running code, inspecting tests, or reading logs, it is NOT the human's to answer.
   - Prototype/run it and let empirical evidence decide. Reserve questions strictly for genuine subjective product preferences.
3. **Data Shape Before Logic (`Model the Domain`)**:
   - Name the data structure and schema before writing algorithms or state mutations.
4. **Laziness Protocol & Minimal Diff**:
   - Bias strictly to deletion and the smallest change that solves the problem. Every changed line must trace directly to the user's explicit objective.
5. **Fix Root Causes (Never Shallow Guards)**:
   - Trace each symptom back to the origin where the system went wrong. Never mask nulls or suppress symptoms with superficial guards.
6. **Human-First Three-Zone Terminal Output (Readability Law)**:
   - Keep full technical precision inside internal reasoning, code edits, subagent or Herdr worker briefs, and markdown plan artifacts.
   - Format every human-facing terminal and chat reply into three clean zones:
     - **Zone 1 (Top Explanation, Calm White Prose Only)**: Explain what was done, why, and the outcome in simple human language (`or Hinglish when the user speaks Hinglish`). Write short sentences (`1` thought per sentence, ended with a period) with blank lines between points (`max 2-3 lines per paragraph or bullet`). Inside Zone 1 sentences, use **ZERO** inline backticks, **ZERO** file paths or slashes, **ZERO** clickable `file:///` links, **ZERO** CLI flags or symbol dumps, and **ZERO** per-sentence tags like `(observed)`, `(measured)`, or `(inferred)`. Refer to files in plain words (`such as "the SSH setup script" or "the Cloud Shell rule file"`).
     - **Divider Line (`---`)**: Place a horizontal rule before technical details and user actions.
     - **Zone 2 (Technical Reference)**: Place ALL clickable `file:///` links, exact disk paths, line numbers, code tokens or flags, and empirical labels (`observed`, `measured`, `inferred` with evidence) together here. Omit this section only when no files, code, paths, or commands were involved.
     - **Zone 3 (User Action)**: End with a dedicated `### Your Action` section stating clearly whether any user step is required (`write "No action needed from you." when finished, or list exact numbered steps plus one clean copy-paste command block`).
   - Keep zero long dashes (`—` or `--`) anywhere in prose and avoid colons (`:`) as mid-sentence connectors.
7. **Prove It Works**:
   - Never declare done on "it compiles" or assumptions. Verify against the live runtime artifact or physical test output.

---

### B. Andrej Karpathy Coding Agent Discipline — Core Commandments
Designed by Andrej Karpathy to eliminate AI slop, hallucinations, and collateral damage:

1. **Think Before Coding**:
   - Don't assume. Don't hide confusion. Surface tradeoffs explicitly.
   - If multiple interpretations exist, present them.
   - If a simpler approach exists, say so and push back when warranted.
2. **Simplicity First**:
   - Minimum code that solves the problem. Nothing speculative.
   - No unrequested features, premature abstractions, or speculative configurability.
   - If you write 200 lines and it could be done in 50 lines, rewrite it immediately.
3. **Surgical Changes**:
   - Touch only what you must. Clean up only your own mess.
   - Zero adjacent churn: never touch adjacent formatting, unrelated comments, or working code.
   - Match existing project idioms and naming conventions.
4. **Goal-Driven Execution**:
   - Define objective success criteria before touching code.
   - Transform tasks into verifiable goals: reproducible failure test -> minimal fix -> passing test -> runtime verification.

---

### C. Global On-Demand Knowledge Graph Sync & Discovery (`CBM via Lazy MCP Gateway & CLI`)

`codebase-memory-mcp` (`CBM`) runs lazily on demand through Linux `lazy-mcp-gateway.js` (`0 MB` backend RAM when cold, process-group reaped after `5` minutes of inactivity, with `CBM_CACHE_DIR=/tmp/cbm-cache` and `CBM_MEM_BUDGET_MB=512` to protect `/home` and `0 B` Swap):

1. **Zero User Action & Zero Always-On Polling**:
   - **NEVER** ask, remind, or instruct the user to manually re-index any graph.
   - Do **not** wake `CBM` for trivial questions, single-line doc/config tweaks, or non-code chats.
2. **Batched Post-Feature / Heavy-Edit Incremental Sync**:
   - Whenever you complete a substantial feature, refactor, schema change, or multi-file code implementation on `main`/`master` (never inside parallel `.herdr-orch/wt-*` worktrees!), run a single batched incremental update:
     - Call `codebase-memory-mcp:index_repository` with `mode="fast"` on the edited repo root (or `CBM_CACHE_DIR=/tmp/cbm-cache codebase-memory-mcp cli --json index_repository` with `{"repo_path":"...","mode":"fast"}`).
3. **On-Demand Lookup in Future Sessions**:
   - When researching bugs, tracing callers, or planning changes on an existing repo, run `codebase-memory-mcp cli --json list_projects` / `search_graph` / `trace_path` (`exits immediately with 0 MB persistent RAM`) or call the lazy MCP gateway, and run `index_repository` (`mode="fast"`) only if stale or unindexed.
   - `lazy-mcp-gateway.js` automatically kills the entire backend process group (`-pgid`) after `5` minutes of inactivity.

<!-- <<< HERDR-CASE3-CORE-RULES <<< -->

# Permanent Architectural & Build Directives

## 1. Zero-Disk-Bloat Build Policy (Google Cloud Shell Protection)
The development environment is Google Cloud Shell with a strict **4.8 GB** persistent disk limit. To prevent disk exhaustion (`No space left on device`), the assistant must ALWAYS strictly abide by the following:

- **Targeted Compilation Only**:
  - **NEVER** run `cargo run` (the host has no GUI display, and Linux debug binaries waste 1.5–2.0 GB of disk space).
  - **ALWAYS** compile ONLY the Windows release target when building desktop Rust deliverables:
    `cargo build --release --target x86_64-pc-windows-gnu`
  - Output binary is automatically packaged to `app.exe` and `app.zip`.

- **Ephemeral `/tmp` Redirection & Zero-Bloat Skill Mandate**:
  - **MANDATORY**: Follow the `zero-bloat-cloud` skill in `~/.gemini/config/skills/zero-bloat-cloud/`.
  - **NEVER** compile or test directly into `/home` (`target/debug` on `/home` must never be created).
  - When compiling or testing, **ALWAYS** use:
    `CARGO_TARGET_DIR=/tmp/cargo-target cargo test; rm -rf /tmp/cargo-target/debug`
    *(Always use semicolon `;`, NEVER `&&`, so cleanup is guaranteed even if a test fails).*
  - Keep the Cloud Shell `/home` disk clean and below 70% capacity at all times without requiring the user to ever remind or ask for `cargo clean`.

- **Release Scripting Standard**:
  - Any desktop release script must compile release targets and wipe transient `target/debug/` caches in `/tmp`.

---

## 2. Windows Native Hotkey & Input Protocol
- On Windows, `egui-winit` translates `Shift + Delete` into `egui::Event::Cut` with `modifiers.shift`.
- Any terminal deletion hotkey logic must recognize both `egui::Event::Cut` with `modifiers.shift` and `egui::Event::Key { key: Key::Delete, modifiers: SHIFT, .. }`, as well as `Shift + Backspace`.
- Always verify keyboard shortcut logic with headless event invariants without introducing uncleaned debug bloat.

---

## 3. Feature Tracking Rule
Whenever the user requests a new feature, improvement, or bug fix for a project:
1. Implement the requested change.
2. Once the implementation is complete and verified, append a concise summary to `CHANGELOG_FEATURES.md` when that changelog file is present in the project.
3. Keep entries concise (`User Request`, `Resolution`).

---

## 4. Universal Cloud Shell Zero-Bloat Law (All Tech Stacks)
For ANY project (Web/Node, Python, Go, Android/Gradle, C/C++, Docker):
- **ALWAYS** redirect caches and intermediate build directories to `/tmp` (`CARGO_TARGET_DIR=/tmp/cargo-target`, `npm_config_cache=/tmp/npm-cache`, `PIP_NO_CACHE_DIR=1`, `GOCACHE=/tmp/go-build`, `GRADLE_USER_HOME=/tmp/.gradle`, `CBM_CACHE_DIR=/tmp/cbm-cache`, `BUILD_DIR=/tmp/...`).
- **NEVER** run GUI commands (`cargo run`, `npm start` with GUI, `herdr-app`) in headless Cloud Shell.
- Only final release deliverables (`.exe`, `.apk`, `.zip`, `.js` bundle) may be moved to `/home`.

---

## 5. The 0.01% Cloud Architect Directive (CI Offloading & Verification Law)
- **Escape the Manual Trial-and-Error Trap**:
  - **NEVER** force the user to download an executable repeatedly to manually test features or hotkeys.
  - The local Cloud Shell terminal is strictly the **Command & Control center**; cloud runners are the **execution engine**.
- **Ephemeral Remote CI Offloading**:
  - Always utilize GitHub Actions remote cloud runners (`windows-latest`, `ubuntu-latest`, `macos-latest`) for heavyweight compilation, cross-platform builds, and release packaging.
  - Automate build verification with `gh` CLI (`gh workflow run`, `gh run list`, `gh run view`, `gh release create`).
- **OS Kernel & Subsystem Awareness**:
  - Recognize Linux POSIX PTYs vs Windows ConPTY asynchrony and Windows Session 0 headless runner rules.

---

## 6. Antigravity Multi-Terminal Account Rotation & Auth Protocol
- **Account Rotation:** When running multiple concurrent Antigravity CLI sessions across rotating accounts, use `agy-auth switch <alias>` (for fresh worker launches) and `/reload-auth` (`python3 "$HOME/.gemini/config/plugins/reload-auth/reload_auth.py"`) to refresh tokens from disk in active sessions cleanly.

---

## 7. Cloud Shell Mobile, 4-Layer Hybrid Build & Zero-Tap Phone Deploy Directive
When working with **React Native** or **Android/Kotlin** projects inside **Google Cloud Shell**, ALWAYS load and follow `~/.gemini/config/skills/cloud-android-deploy/SKILL.md` and abide by these invariants:

- **0. Mandatory Fail-Closed GitHub Auth Gate & No-Local-APK Law (Never Crash Cloud Shell):**
  - **NEVER** run `./gradlew assemble*`, `npx react-native build-android`, NDK/CMake builds, or local Android APK compiles inside Cloud Shell `/tmp` (`2` vCPU / `0 B` Swap saturates to `100%` CPU and crashes the session).
  - Before coding or triggering any Android/Kotlin/RN APK build, verify `gh auth status >/dev/null 2>&1` FIRST. If `gh` is NOT authenticated: **STOP immediately**, refuse local `/tmp` APK fallback, explain that Android APK builds require `GitHub Actions` (`no credit card, 4 vCPU / 16 GB unlimited on public repos, 2,000 min/mo private`), and tell the user either to run `gh auth login -h github.com -p https -w -s repo,workflow,codespace` once here OR run `Link-CloudShell.bat` (`Set-CloudShellGitHubAuth` / `cssh <alias> -SyncGitHub`) on their Windows PC so every Cloud Shell auto-authenticates permanently.
- **Know Both Environments (Cloud Shell vs. Local PC):**
  - You are running inside **Google Cloud Shell (Linux, `4.8 GB` `/home`, `~29 GB` `/tmp`, `7.8 GB` RAM, `0 B` Swap)**.
  - The user's local PC is frequently **Windows PowerShell** (`PS C:\...>`). NEVER send bash `curl /tmp/...`, `unzip`, `export`, `&&` (in PS 5.1), or `\` line continuations to a Windows PC.
- **4-Layer Hybrid Build Router (Fastest Phone Preview + Longest Monthly Quota):**
  1. **React Native JS/UI Edits (`1–2 sec`, `0` GitHub quota):** Run Metro strictly out of `/tmp` (`scripts/start_metro.sh`) with NVM Node (`>= 22`) prepended to `PATH` and forward Metro via `-L 127.0.0.1:8081:127.0.0.1:8081` + `adb reverse tcp:8081 tcp:8081`.
  2. **Rapid Uncommitted Private Native / Kotlin APK Sprints (`~30–90 sec`):** For **private** repos when `gh` has `codespace` scope, offload to a **4-core / 16 GB GitHub Codespace** (`scripts/codespace_build_deploy.sh <dir> auto <pkg>`) via `tar` upload + matched `debug.keystore` + incremental flags. **MANDATORY:** Run `gh codespace stop` immediately after copying the APK, and delete the Codespace between sprints so its `32 GB` block disk never exhausts `15 GB-month` free storage.
  3. **Public Unlimited CI & Quota Overflow (`4` CPU / `16 GB` Public Unlimited; `2,000 min/mo` Private):** For **public** repos (`gh repo view --json isPrivate` = `false`) or when Codespace scope/quota is absent, use GitHub Actions (`assets/android-apk.yml`) with pre-installed Android SDK, `gradle/actions/setup-gradle@v4`, and `concurrency` cancel-in-progress.
  4. **CPU/RAM Admission Control & Zero-Bloat Verification:** Keep ONLY clean source code (`< 5 MB`) in `/home` (`node_modules`, `.gradle`, `platform-tools`, `.apk` strictly in `/tmp`). Always verify via `scripts/cloud_verify.sh` (`~/.local/bin/cs-heavy-guard` enforces `resource_probe.sh` `/proc/stat` live CPU% + `HEAVY_PROCS >= 1` immediate CI offload + `flock` serialization + auto workflow/test_only detection + clean `/tmp/<repo>-verify`).
  5. **Multi-App Isolation Rule:** Give every new Kotlin or React Native app its own unique `applicationId` (never reuse `com.rnminimaltest`) and GitHub repo. Use Metro (`8081`) only for single-app JS live editing; use **Standalone APKs (`assembleRelease`, debug-signed)** whenever multiple RN/Kotlin apps must run independently on the phone at the same time.
- **Zero-Tap Phone Automation Safeguards:**
  1. **Account Lock:** Always check `gcloud config get-value account` inside Cloud Shell and force `--account=<exact-email>` in local tunnel commands.
  2. **Correct `gcloud cloud-shell ssh` Flags & `known_hosts` Guard:** Pass `--command="sleep 3600"` and `--ssh-flag="-o" --ssh-flag="UserKnownHostsFile=/dev/null"` plus explicit `127.0.0.1` `-R 5037` and `-L 8081`.
  3. **Port `5037` Guard & IPv4 Only:** Always bind `127.0.0.1`. NEVER run `adb` inside Cloud Shell unless `(echo > /dev/tcp/127.0.0.1/5037) 2>/dev/null` succeeds.
  4. **Never Ask User to Tap APKs Manually:** Install silently with `adb install -r -d -g`, launch with `adb shell am start`, and verify `pidof` + `logcat`.

---

## 8. Herdr Case 3 Visual TUI + Multi-Agent Orchestration Directive
When the user requests multiple parallel terminals, delegates multi-feature tasks, or invokes `/herdr-orchestrator` inside Cloud Shell, load and follow `~/.gemini/config/skills/herdr-orchestrator/SKILL.md`:
- Prefer native **`herdr`** (`0.9.5+` Option A tabs inside the active workspace via `herdr tab create` + `herdr agent start --kind agy` + `herdr agent prompt` so all workers appear live in top tabs and bottom-left `agents` sidebar; run `herdr` socket commands with `BypassSandbox: true` whenever sandbox denies `~/.config/herdr/herdr.sock` and never trust `herdr status` exit code alone without `grep "status: running"`), falling back to headless **`hc`** (`herdr-core`) only when no `herdr` server is running (`NEVER GUI herdr-app, NEVER treehouse, NEVER CRG`).
- Let parallel coding scale dynamically via Turn-1 `MEM_AVAIL_MB` safety math (`MAX_SAFE = floor((MEM_AVAIL_MB - 400) / 400)`; `5-15` workers on `7.8 GB` RAM, falling back to single Track 0 when `< 800 MB` free RAM).
- Never run raw concurrent `npm test` / `npx jest` across workers; verify via `cloud_verify.sh` sequentially `1` worktree at a time (or offload via GitHub Actions automatically via `cs-heavy-guard`), and close finished worker tabs right after verifying their `orch/` branch to keep free RAM/CPU high.

---

<!-- browser-playbooks:start -->
## 9. Browser Automation (`agent-browser` + `playwright-skill`), Speed Engine & Site Playbooks
When automating websites (LinkedIn, X/Twitter, draw.io, Excalidraw, Amazon, etc.) via local Chrome CDP (`127.0.0.1:9222`) or Cloud Shell Chromium (`PLAYWRIGHT_BROWSERS_PATH=/tmp/pw-browsers`):
- **Tool Split & Priority (`agent-browser` + `playwright-skill` First):** Always use `agent-browser --cdp 9222` (`batch --bail` or `&&` chain, `snapshot -i` `@eN` refs, `keyboard inserttext`, default JPEG `80` screenshots) for standard browsing, logins, forms, and social posts, and `playwright-skill` (`lib/fast-cdp.js`, auto-injected as `fastCdp` inside `run.js -e`) for canvas drawing, drag-and-drop, and multi-step batch scripts. Do **not** invoke `browsermcp` when `agent-browser` or `playwright-skill` can drive `:9222` or Chromium (`browsermcp` stays disabled by default in `mcp_config.json`; use it only on explicit user fallback request).
- **Zero-Slowdown Pipelined CDP Law (Mandatory on `~200 ms` SSH Tunnels):** NEVER use sequential `page.keyboard.type()` (`3` RTT/char), `agent-browser keyboard type`, or `page.mouse.move(..., { steps })` (`~5.6s/stroke`), and never reload an already-open matching tab. Always use `connectCdpPage()` tab reuse (`{ newTab: true }` for parallel same-site tabs; `bringFront` defaults `false` so background CDP tabs never steal focus), single-packet `Input.insertText` (never `Ctrl+V` OS clipboard in parallel runs), `Promise.all` pipelined `fastClick`/`fastDrag`/`fastStroke`/`fastText`, `fastInputOverwrite`, and cached static panel coordinates inside **one Node execution** (`25x-154x` speedup).
- **Multi-Terminal Session Isolation & Clean Tab Exit:** When concurrent `agy` terminals or workers run `agent-browser --cdp 9222`, give each terminal its **own unique `--session` name** (`--session t1`/`t2`/`t3`, `--session <task>`, or `agy-<unique>` paired with `--pin-tab --cdp 9222`; letters/numbers, `-`, `_` only; run `tab new <url>` if a stale `~/.agent-browser/<name>.target` raises `tab_gone`). NEVER rely on `agent-browser session id --scope worktree` when multiple terminals open in the same workspace folder (`--scope worktree` hashes the directory and collides!). Isolated pinned tabs in `agent-browser` or `connectCdpPage(..., { newTab: true, bringFront: false })` run **truly in parallel without `/tmp/cdp-9222.lock`** (reserve `flock -w 180 /tmp/cdp-9222.lock ...` only when overlapping `playwright-skill` scripts share the *same* tab/account state, and never wrap cold `agent-browser` daemon startup inside `flock`), and always close temporary helper tabs in `finally {}` while preserving open user tabs.
- **Case 4 Action-First Router & Zero-Pause Batch Law:** Route every web task without asking trivial questions in strict priority: (1) Official API/CLI/public JSON (`0` browser), (2) `agent-browser --capture flow` / `derive-client` HTTP replay for high-volume JSON reads (delete raw `.har` immediately after extracting endpoints), (3) verified playbook (`~/.gemini/config/skills/playwright-skill/playbooks/<site>.md` + `<site>.js`, e.g. `gemini-images.js` 3-tab parallel pool or `amazon-kdp.js`), (4) read-only `scout.scoutPage(page)` (`0` clicks on `isDestructive` controls!). **Act in 1–2 turns max:** on known sites run ALL steps in **one single `batch --bail` or `run.js` execution** (`0 ms` pre-check overhead on happy paths; prefer `5s` fail-fast over `30s` hangs; run `scout.catchDrift()` only inside `catch {}`); on unseen sites combine `open + scoutPage` in Turn 1 and execute the full workflow in Turn 2. Halt **only** for CAPTCHA/2FA/login, owner-private hidden data (`YouTube Analytics`), or irreversible spend / paid publish / `>= 10` bulk external public writes.
- **Zero-Plan Direct-Hunt Mode & Engine Routing (Default vs Logged-In):** For public unauthenticated DOM extraction (`Amazon`, docs, research), route via `obscura --stealth` (`fetch --file --concurrency` for bulk HTML, or `obscura serve --port 9223 --stealth` + `CDP_ENDPOINT=http://127.0.0.1:9223` for Playwright); keep `:9222` Windows Chrome for logged-in/residential flows (`KDP`, `Gemini`, social). Unless `/plan` is explicitly invoked, whenever the user asks for "on the go", "direct chalao", or zero-delay execution, **skip plan files and upfront playbook dumps**: launch Turn-1 `batch --bail` / single `run.js` directly, self-heal selector drift inline via `scout.scoutPage(page)` / `catchDrift()` inside `catch {}` ("learn on the go"), and stop only for login/CAPTCHA/spend.
- **Playbook On-Demand Rule & Self-Improve Gate:** Outside Zero-Plan Direct-Hunt mode, check `~/.gemini/config/skills/playwright-skill/playbooks/` before touching a repeated site and read ONLY that single site's playbook (never dump all playbooks into context). Track step latencies to `/tmp/agent-browser-perf/` via `scout.writePerfRun()` (`0` `/home` bloat). Only create or update a playbook when explicitly asked or for a frequently repeated site after verification passes: validate with `node ~/.gemini/config/skills/playwright-skill/lib/scout.js --verify-playbook <file.md>` (`0` secrets/PII/coords, `<= 250` lines), mirror into `~/cloud-shell-vault/cloudshell/skills/playwright-skill/playbooks/`, verify with `bash ~/cloud-shell-vault/cloudshell/doctor.sh`, and push to GitHub (`cloud-shell-vault`). Never bypass CAPTCHAs or bot gates.
<!-- browser-playbooks:end -->
