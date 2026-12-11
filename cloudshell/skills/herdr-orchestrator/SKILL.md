---
name: herdr-orchestrator
description: >-
  Orchestrate parallel Antigravity (agy) worker terminals natively inside Linux Herdr (`herdr` 0.9.5+
  TUI tabs + bottom-left Agents sidebar, with headless `hc` fallback only outside `herdr`) on Google
  Cloud Shell with isolated git worktrees, `/tmp` shared dependency symlinks, Turn-1 CBM CLI + `rg -n`
  recon, adaptive live-RAM uncapped scaling with Track 0 fallback, zero-polling `herdr agent wait`
  supervision, serial `cloud_verify.sh` + GitHub Actions offloading, and multi-Gmail quota recovery.
  Activate whenever the user asks to open/launch multiple terminals, delegate parallel tasks, supervise
  worker terminals in Herdr, or invokes /herdr-orchestrator. Never activate for ordinary single-terminal
  questions, single-file edits, or normal chats.
---

# Herdr Cloud Shell Multi-Agent Orchestrator (`herdr` Visual Tabs + `hc` Fallback)

Use native Linux `herdr` (`0.9.5+`), `git`, `rg`, `jq`, `codebase-memory-mcp`, `~/.gemini/config/skills/cloud-android-deploy/scripts/cloud_verify.sh`, and `deploy_phone.sh` (`falling back to hc only when no herdr server is active`).
Never launch bare `herdr` from inside an agent tool call (`opens interactive TUI and hangs`) and never look for desktop `herdr-app` GUI windows or `treehouse` inside Cloud Shell.

> **CRITICAL SANDBOX IPC RULE:** On Linux Cloud Shell, Antigravity's command sandbox blocks Unix socket connections to `~/.config/herdr/herdr.sock` outside the repo, AND `herdr status` still exits `0` while printing `status: not running`. ALWAYS verify running state with `herdr status | grep -q "status: running"` (`NEVER exit code alone`). Whenever `HERDR_ENV=1` or `[ -S "$HOME/.config/herdr/herdr.sock" ]` and sandboxed `herdr` prints `not running`, IMMEDIATELY re-run with `BypassSandbox: true`, and keep `BypassSandbox: true` for all `herdr` socket commands (`status`, `workspace`, `tab`, `agent`, `pane`) — **NEVER** fall back to `hc` while `HERDR_ENV=1` or `herdr.sock` exists!

---

## 0. Progressive Decision Gate (Before Opening Any Terminal)

1. **Question vs Action Gate:** If the user is asking a diagnostic, feasibility, or status question (`"kya yeh kiya?"`, `"kaise kaam karega?"`, `"audit karo"`), **STOP and answer ONLY**. Make zero edits and launch zero terminals until explicit go-ahead.
2. **Adaptive Dispatch Gate (`Uncapped When RAM Exists, 800 MB Track 0 Floor`):**
   - Check live memory via `resource_probe.sh --env`: compute `MAX_SAFE=$(( (RES_MEM_AVAIL_MB - 400) / 400 ))` (`reserving 400 MB OS headroom + ~354-400 MB per agy session`).
   - **Track 0 Floor (`MAX_SAFE < 1`, e.g. `< 800 MB` free RAM):** Skip parallel spawning cleanly and execute inside this single session so workers never hit Linux OOM `SIGKILL 137` (`0 B Swap`).
   - **Parallel Dispatch (`MAX_SAFE >= 1` and (`/herdr-orchestrator` invoked OR `2+` distinct features/UI variants)):** Spawn parallel worker tabs cleanly up to `MAX_SAFE` (`no artificial 2-3 cap`; `5-15` workers on `7.8 GB` RAM, with `cloud_verify.sh` offloading heavy tests to GitHub Actions whenever RAM drops below `1500 MB`).
   - **Tiny Single-File Fixes:** Handle directly in Track 0 when `/herdr-orchestrator` was not requested.
   - **Plan Is Optional (`Direct Build Default`):** For multi-feature prompts, go straight to **Build mode (`-- --dangerously-skip-permissions`)** unless user asks for planning first (`-- --mode plan --dangerously-skip-permissions`).

---

## 1. Pre-Flight, Runtime Detection & Zero-Double-Read Partitioning

1. **Detect Active Visual Runtime (`herdr` 0.9.5 Option A vs Headless `hc` Fallback):**
   - **Preferred Visual Mode (`herdr` TUI):** Verify inside Turn 1 (`using BypassSandbox: true if sandbox denies ~/.config/herdr/herdr.sock`):
     - Check `( [ "${HERDR_ENV:-}" = 1 ] || [ -S "$HOME/.config/herdr/herdr.sock" ] )` and verify `HERDR_ENV=1 HERDR_SOCKET_PATH="${HERDR_SOCKET_PATH:-$HOME/.config/herdr/herdr.sock}" herdr status 2>/dev/null | grep -q "status: running"`.
     - **Hard Guard:** If `HERDR_ENV=1` is set OR `~/.config/herdr/herdr.sock` exists on disk, NEVER silently skip to `hc` without testing `herdr status` with `BypassSandbox: true`.
     - If active, set `ORCH_BACKEND=herdr` (`and run all herdr tab/agent/pane/workspace calls with BypassSandbox: true`). Capture target workspace `WS_ID="${HERDR_WORKSPACE_ID:-}"` (if empty, read first workspace from `herdr workspace list | jq -r '.result.workspaces[0].workspace_id // .workspaces[0].workspace_id // empty'`). All workers launch as **Option A tabs inside `$WS_ID`**, so they immediately show up in **top-left `spaces` -> tabs -> bottom-left `agents` sidebar**.
   - **Headless Fallback Mode (`hc`):** ONLY when `herdr status | grep -q "status: running"` is false even outside the sandbox (`no herdr server running`), set `ORCH_BACKEND=hc` and use `hc ls --json` / `hc run --bg` with `agy-worker` / `agy-planner` templates (`reminding user of hc ls / hc read / hc attach`).
2. **Balanced Agent-Decided Sizing & Serial `cloud_verify.sh` Rule:**
   - Partition `2-10+` features evenly by complexity (`never overload one worker with 5 modules while another gets 1 tiny file`).
   - Parallel coding runs freely; heavy checks run **strictly `1` worktree at a time** after coding finishes via `cloud_verify.sh`. Keep `workmode` active if running multi-worker sprints so Cloud Shell's 20m idle timeout never stops the VM mid-flight (`run workmode-off afterwards`).
3. **2-Step Parent-First CBM CLI + `rg -n` Fast Launch SLA (`~2.4s Recon`):**
   - **Turn 1 (`1` Batched Bash Command Only):** Run ONE batched command combining:
     - Runtime probe (`BypassSandbox: true` for `herdr` IPC): `herdr status | grep "status: running" && herdr workspace list && herdr agent list` (`or hc ls --json` only if `herdr server` genuinely is not running)
     - `bash ~/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh --env`
     - `git -C "<repo>" branch --show-current` and `git -C "<repo>" status --short`
     - `git -C "<repo>" ls-files`
     - `head -n 120 "<repo>/AGENTS.md" 2>/dev/null || true`
     - `rg -n -m 5 "<exact-ui-or-symbol-tokens>" "<repo>" <external-html>`
     - AND (when `codebase-memory-mcp` is installed and `cli --json list_projects` matches `<repo>`):
       `echo '{"query":"<keywords>"}' | CBM_CACHE_DIR=/tmp/cbm-cache codebase-memory-mcp cli --json search_graph --project "<id>" 2>/dev/null || true` and `trace_path` (`~1.5s`, exits immediately with `0 MB` idle daemon RAM!).
   - **Settle Ownership Before Splitting:** Never run whole-file `read_file` on `1,000+`-line files in Main; use CBM `trace_path` + `rg -n -m 5` clues (`plus at most 1-2 micro-reads <= 40 lines if needed`) so two workers never edit the same helper or file.
   - **Turn 2 (`Exclude, Stage, Worktrees, Symlink /tmp Deps & Spawn ALL`):** Prepare shared `/tmp/<repo>-deps/node_modules` (`if package.json exists`), add `.herdr-orch/` to `<repo>/.git/info/exclude`, create worktrees + symlink `node_modules` from `/tmp`, copy `.herdr-orch/` (`user-request.md`, `brief-<slug>.md`, `inputs/`) into each worktree, and launch ALL worker tabs.
4. **Idle-First Worker Reuse:**
   - Check `herdr agent list` (`or hc ls --json` in fallback) first. If a live `idle` or `done` worker already sits in matching clean project/worktree context, reuse it via `herdr agent prompt "<target>" "<new task>"` (`or hc send --if idle`) instead of opening duplicates.

---

## 2. Mode Selection & Workspace Isolation

1. **Plan Is Optional (`Direct Build Default`):**
   - Clear feature/UI slices -> Build agent (`-- --dangerously-skip-permissions`).
   - High-risk refactors, audits, or ambiguous architecture -> Planner agent (`-- --mode plan --dangerously-skip-permissions`).
2. **Dynamic Worktree Isolation (`Native Git + /tmp Symlinks`):**
   - Run `git -C "<repo>" rev-parse --is-inside-work-tree`:
     - **True (`code edits`):**
       1. Dynamically create `<repo>/.herdr-orch/wt-<slug>` on branch `orch/<slug>` for as many clean slices (`<= MAX_SAFE`) as needed. Append `.herdr-orch/` to `<repo>/.git/info/exclude` if missing so worktree `.herdr-orch/` artifacts stay invisible to `git status` and CI pushes.
       2. Ignore unrelated dirty untracked files; pause only if dirty **tracked** edits overlap an assigned slice.
       3. Share untracked env/deps without bloating `/home`: copy `.env*` / `local.properties` if present; for JS/RN repos ensure shared `/tmp/${REPO_KEY}-deps/node_modules` exists once and run `ln -sfn "/tmp/${REPO_KEY}-deps/node_modules" "<wt>/node_modules"` (`0 MB` in `/home`).
     - **False or read-only research tasks:** Pass `<cwd>` directly and assign distinct `.herdr-orch/<slug>.md` filenames.

---

## 3. Visual Tab Launch (`herdr` 0.9.5 Option A), Brief Prep & Readiness Gates

1. **Canonical Visual Launcher (`herdr tab create` + `herdr agent start` + `herdr agent prompt` — run `herdr` IPC commands with `BypassSandbox: true`):**
   - Copy `<repo>/.herdr-orch/{user-request.md,brief-<slug>.md,plan-<slug>.md,inputs/}` into `<worker-cwd>/.herdr-orch/` so every worker accesses everything locally inside its `--cwd`.
   - Record all spawned `<slug>:<tab_id>:<pane_id>:<agent_name>` entries in `<repo>/.herdr-orch/.tabs` (`cleaned up at close`).
   - Sanitize `<agent_name>` to match `^[a-z][a-z0-9_-]{0,31}$` and ensure uniqueness against `herdr agent list`.
   - Start the sidebar braille spinner daemon once per workspace (`BypassSandbox: true`; singleton `flock` skips duplicates with zero polling/RAM bloat): `python3 ~/.gemini/herdr-spinner.py --daemon 2>/dev/null || true`.
   - **Step A (`Create Tabs in Active Workspace without Stealing Focus`):**
     ```bash
     TAB_JSON="$(herdr tab create --workspace "$WS_ID" --cwd "<worker-cwd>" --label "<slug>" --no-focus)"
     TAB_ID="$(printf '%s\n' "$TAB_JSON" | jq -r '.result.tab.tab_id // .tab.tab_id // empty')"
     PANE_ID="$(printf '%s\n' "$TAB_JSON" | jq -r '.result.root_pane.pane_id // .root_pane.pane_id // empty')"
     ```
   - **Step B (`Wait 1s for Shell Prompts, then Start Interactive agy in Parallel`):**
     ```bash
     sleep 1
     # Build worker (replace args after `--` with `--mode plan --dangerously-skip-permissions` for planners):
     herdr agent start "<agent_name>" --kind agy --pane "$PANE_ID" --timeout 60000 -- --dangerously-skip-permissions
     ```
     - You may run `herdr agent start` across the `N` newly created panes in parallel (`&` + `wait`) so `N` workers boot in ~`5-10s`.
   - **Step C (`Folder-Trust Dialog & Prompt Delivery`):**
     - Inspect `herdr agent list` (`and if any start failed/timed out or shows blocked`, run `herdr pane read "$PANE_ID" --source recent-unwrapped --lines 25`).
     - If `"Do you trust"` appears, clear it via `herdr pane send-keys "$PANE_ID" enter`, sleep `2`, and verify readiness.
     - Submit the task prompt via **`herdr agent prompt`** (**do NOT pass `--wait` during parallel dispatch** so all `N` workers begin working concurrently!):
       ```bash
       herdr agent prompt "<agent_name>" "WORKER_NAME=<slug>. Read .herdr-orch/brief-<slug>.md BEFORE acting (treat pinned clues as fast hints), obey its Worker Rules, execute inside <worker-cwd>, write your 5-10 line receipt to .herdr-orch/<slug>.md, and end your turn cleanly when DONE or BLOCKED."
       ```
     - Run `herdr agent list` after `2-3s` to confirm all workers appear in **bottom-left `agents` sidebar** and show `working`.
2. **Mandatory Zero-Compression Brief Prep (`Embedded Worker Rules`):**
   - Because `herdr agent start --kind agy` does not inject `herdr-core/templates`, embed these exact `Worker Rules` inside `brief-<slug>.md` alongside full verbatim requirements + Turn-1 map clues (`pinned file slice, CBM helpers/lines, SKILL.md paths, Repo Guardrails, cohesive 150-400 line reads`):
     - Never modify unrelated files, never call `index_repository` inside worktrees, never run `npm install`/`yarn` into `/tmp` `node_modules` symlinks, and never merge to `main`/`master` or run `adb install`/`deploy_phone.sh`.
     - Run ONLY lightweight single-process syntax checks (`npx tsc --noEmit` in `/tmp` or lint); NEVER run raw `npm test`, `npx jest`, `vitest`, or `./gradlew` (`~/.local/bin/cs-heavy-guard` gates direct test calls, and Main serializes verification via `cloud_verify.sh` + GitHub Actions offload).
     - Commit clean edits onto `orch/<slug>` before reporting `DONE`.
     - If blocked on an ambiguity or fork, write `QUESTION:` / `BLOCKED:` options in `.herdr-orch/<slug>.md` and end your turn cleanly (`never prompt the human user directly`).
     - Write a compact `5-10` line receipt in `.herdr-orch/<slug>.md` (`Status`, `Verification`, `Contract`/`Blockers`) and end turn cleanly (`triggers idle/done -> wakes Main automatically`).
3. **Headless `hc` Fallback (`Only When ORCH_BACKEND=hc`):**
   - If `herdr` server is absent, spawn via `hc run --bg --json --name "<slug>" --cwd "<worker-cwd>" agy-worker ...` (`adding --outlive-parent when HC_TERMINAL_ID is empty`), clear trust via `hc keys <slug> enter`, and check `first_message.sent`.

---

## 4. Non-Blocking Supervision & Two-Way Communication

1. **Zero-Polling Multi-Agent Wait (`herdr agent wait` + `wait -n`, `NEVER Poll in Sleep Loops`):**
   - **Strict Prohibition:** Never run `while sleep` loops checking `herdr agent list` or `hc ls`.
   - Note `--timeout` in `herdr agent wait` is **milliseconds** (`180000` = `3` min). Wait across all active `herdr` workers in ONE background bash command (`with BypassSandbox: true`) without polling:
     ```bash
     for t in <agent_1> <agent_2> ...; do
       ( herdr agent wait "$t" --timeout 180000 >/dev/null 2>&1 && printf 'EVENT:%s\n' "$t" ) &
     done
     wait -n 2>/dev/null || true
     kill $(jobs -p) 2>/dev/null || true
     wait 2>/dev/null || true
     herdr agent list
     ```
   - *(In `hc` fallback mode, use `hc wait --children any --timeout 180 --json` or `hc events --json`.)*
   - Re-arm cleanly if `180s` elapses while workers remain `working`.
   - Give the user a short status line (`"Launched N workers as tabs in Herdr workspace $WS_ID; all workers are visible in the top tab bar and bottom-left Agents sidebar."`) and end your turn cleanly.
2. **Two-Way Steering & Plan-to-Build Handoff:**
   - Main -> Worker (`follow-up / Tier 1 / retry`): `herdr agent prompt "<agent_name>" "<decision / follow-up>"` (`in hc fallback: hc send --if idle`).
   - Worker -> Main: Delivered via agent state transition (`working` -> `idle`/`done`/`blocked` waking `herdr agent wait`) plus `<wt>/.herdr-orch/<slug>.md`.
   - For **Plan -> Build**, planner writes `.herdr-orch/plan-<slug>.md` starting with a `<= 20` line `## EXECUTIVE SUMMARY & BOSS DECISIONS` header; Main reads top 25 lines and passes `.herdr-orch/plan-<slug>.md` to builders.

---

## 5. Boss Protection IQ Filter & Serial Verification

1. **2-Tier Escalation Filter:** Read `<wt>/.herdr-orch/<slug>.md` + `herdr pane read "$PANE_ID" --source recent-unwrapped --lines 40` (`or hc read --lines 40` in fallback).
   - **Tier 1 (Routine code/naming/import/lint choices):** Resolve autonomously via `herdr agent prompt "<agent_name>" "..."`.
   - **Tier 2 (Auth, schema, destructive, UI/product fork):** Pause worker and ask the user with crisp options.
2. **Fast Audit, Serial `cloud_verify.sh` (`1` Worktree at a Time) & Auto-Retry:**
   - Audit `<wt>/.herdr-orch/<slug>.md` and `git -C "<wt>" diff --stat`. Auto-retry up to `2` rounds via `herdr agent prompt` if syntax checks or receipts fail.
   - Verify completed worktrees strictly **one at a time**:
     ```bash
     bash ~/.gemini/config/skills/cloud-android-deploy/scripts/cloud_verify.sh --auto-push "<wt>"
     ```
   - Close verified finished worker tabs cleanly right away (`herdr tab close "$TAB_ID"`; keep work persisted safely on `orch/<slug>` git branch + `<wt>/.herdr-orch/<slug>.md`, holding at most `1` reviewer tab open if needed) so idle `400 MB` `agy` sessions do not bloat RAM or CPU before the next wave or Boss merge.

---

## 6. Multi-Gmail Quota Recovery (`Safe In-Tab Restart`)

If `herdr pane read "$PANE_ID" --source recent-unwrapped --lines 40` shows API quota exhaustion / rate-limit failure:
1. Never destroy `<wt>` or discard commits (`orch/<slug>` commits remain intact on disk).
2. If you want an in-place credential refresh after updating disk tokens, `/reload-auth` can reload sessions; otherwise switch account cleanly: send `herdr pane send-keys "$PANE_ID" ctrl+c`, run `agy-auth switch <alias>`, then start fresh in `<worker-cwd>` via `herdr agent start "<agent_name>-r2" --kind agy --pane "$PANE_ID" --timeout 60000 -- --dangerously-skip-permissions` (`pointing explicitly to .herdr-orch/brief-<slug>.md, .herdr-orch/<slug>.md, and git diff rather than bare agy -c across parallel workers`).

---

## 7. Zero-Token Git Check, Preview, Phone Deploy & Cleanup

1. **Strict Merge & Device Gate:** Workers NEVER merge to `main` and NEVER call `deploy_phone.sh` or `adb install`. Orchestrator never merges without explicit Boss approval.
2. **Two Safe Preview / Install Modes:**
   - **Web Preview Mode:** Track server PIDs in `<repo>/.herdr-orch/.preview-pid`; stop previous preview cleanly (`kill -TERM "$pid" 2>/dev/null; sleep 1; kill -KILL "$pid" 2>/dev/null || true`) and stagger ports (`5174`, `5175`...).
   - **Mobile APK Preview / Cumulative Install Gate:** Before building/installing, check `git merge-base --is-ancestor main <branch>` + `.herdr-orch/.installed` (`<branch>@<short_sha>|<mode>`). Build `1x` via `android-apk.yml` or `codespace_build_deploy.sh` and deploy silently from Main via `deploy_phone.sh`.
3. **Non-Destructive Full Cleanup (`Tabs + Worktrees + CI Branches`):**
   - Never run `herdr tab close`, `hc kill`, or `git worktree remove` on unmerged work without user approval.
   - After Boss merge or explicit discard: stop `.preview-pid`, close worker tabs (`herdr tab close "$TAB_ID"`, or `hc kill`/`hc rm` in fallback), remove worktree (`git worktree remove "<wt>"`), delete local branch (`git branch -D "orch/<slug>" 2>/dev/null || true`), and delete any CI-pushed temporary remote branch (`git push origin --delete "orch/<slug>" 2>/dev/null || true`).
