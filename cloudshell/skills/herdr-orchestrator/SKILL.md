---
name: herdr-orchestrator
description: >-
  Orchestrate parallel Antigravity (agy) worker terminals natively inside headless Linux Herdr (`hc`)
  on Google Cloud Shell with isolated git worktrees, `/tmp` shared dependency symlinks, Turn-1 CBM CLI
  + `rg -n` recon, adaptive live-RAM uncapped scaling with Track 0 fallback, zero-polling `hc wait` /
  `hc events` supervision, serial `cloud_verify.sh` + GitHub Actions offloading, and multi-Gmail quota
  recovery. Activate whenever the user asks to open/launch multiple terminals, delegate parallel tasks,
  supervise worker terminals in Herdr, or invokes /herdr-orchestrator. Never activate for ordinary
  single-terminal questions, single-file edits, or normal chats.
---

# Herdr Headless Cloud Shell Multi-Agent Orchestrator (`hc`)

Use native Linux `hc`, `git`, `rg`, `jq`, `codebase-memory-mcp`, `~/.gemini/config/skills/cloud-android-deploy/scripts/cloud_verify.sh`, and `deploy_phone.sh`.
Never look for desktop `herdr-app` GUI windows or `treehouse` inside headless Google Cloud Shell.

---

## 0. Progressive Decision Gate (Before Opening Any Terminal)

1. **Question vs Action Gate:** If the user is asking a diagnostic, feasibility, or status question (`"kya yeh kiya?"`, `"kaise kaam karega?"`, `"audit karo"`), **STOP and answer ONLY**. Make zero edits and launch zero terminals until explicit go-ahead.
2. **Adaptive Dispatch Gate (`Uncapped When RAM Exists, Safe Track 0 Floor`):**
   - Check live memory via `resource_probe.sh --env`: compute `MAX_SAFE=$(( (RES_MEM_AVAIL_MB - 1200) / 400 ))` (`each agy session takes ~354-400 MB RSS + ~35 MB lazy gateway`).
   - **Track 0 Floor (`MAX_SAFE < 1`, e.g. `< 1600 MB` free RAM):** Skip parallel spawning cleanly and execute inside this single session so workers never hit Linux OOM `SIGKILL 137`.
   - **Parallel Dispatch (`MAX_SAFE >= 1` and (`/herdr-orchestrator` invoked OR `2+` distinct features/UI variants)):** Spawn parallel `hc` workers cleanly up to `MAX_SAFE` (`no artificial 2-3 cap`; `5-10+` workers run safely on `7.8 GB` RAM).
   - **Tiny Single-File Fixes:** Handle directly in Track 0 when `/herdr-orchestrator` was not requested.
   - **Plan Is Optional (`Direct Build Default`):** For multi-feature prompts, go straight to **Build mode (`agy-worker`)** unless user asks for planning first.

---

## 1. Pre-Flight & Zero-Double-Read Partitioning

1. **Check Herdr & Caller Context (`Inside Turn-1 Command`):**
   - Run `hc ls --json` (`starts herdr-core automatically if stopped`). Remind user in your summary that `hc ls`, `hc read <slug>`, and `hc attach <slug>` (`Ctrl+\` detaches) view live background workers anytime.
   - Inspect `$HC_TERMINAL_ID`:
     - **Non-empty (`e.g. Main started via agy-orch` / `hc run agy`):** Set `PARENT_ID=$HC_TERMINAL_ID`. Workers get `--parent` automatically and can push replies back via `hc send $PARENT_ID "..."`, and you can use `hc wait --children any`.
     - **Empty (`Main started as bare agy in SSH bash`):** Set `PARENT_ID=""`, spawn workers with `--outlive-parent`, and track explicit worker names via `hc wait <slug>` / `hc events --json`.
2. **Balanced Agent-Decided Sizing & Serial `cloud_verify.sh` Rule:**
   - Partition `2-10+` features evenly by complexity (`never overload one worker with 5 modules while another gets 1 tiny file`).
   - Parallel coding runs freely; heavy checks run **strictly `1` worktree at a time** after coding finishes via `cloud_verify.sh`. Keep `workmode` active if running multi-worker sprints so Cloud Shell's 20m idle timeout never stops the VM mid-flight (`run workmode-off afterwards`).
3. **2-Step Parent-First CBM CLI + `rg -n` Fast Launch SLA (`~2.4s Recon`):**
   - **Turn 1 (`1` Batched Bash Command Only):** Run ONE batched command combining:
     - `hc ls --json`
     - `bash ~/.gemini/config/skills/zero-bloat-cloud/scripts/resource_probe.sh --env`
     - `git -C "<repo>" branch --show-current` and `git -C "<repo>" status --short`
     - `git -C "<repo>" ls-files`
     - `head -n 120 "<repo>/AGENTS.md" 2>/dev/null || true`
     - `rg -n -m 5 "<exact-ui-or-symbol-tokens>" "<repo>" <external-html>`
     - AND (when `codebase-memory-mcp` is installed and `cli --json list_projects` matches `<repo>`):
       `echo '{"query":"<keywords>"}' | CBM_CACHE_DIR=/tmp/cbm-cache codebase-memory-mcp cli --json search_graph --project "<id>" 2>/dev/null || true` and `trace_path` (`~1.5s`, exits immediately with `0 MB` idle daemon RAM!).
   - **Settle Ownership Before Splitting:** Never run whole-file `read_file` on `1,000+`-line files in Main; use CBM `trace_path` + `rg -n -m 5` clues (`plus at most 1-2 micro-reads <= 40 lines if needed`) so two workers never edit the same helper or file.
   - **Turn 2 (`Exclude, Stage, Worktrees, Symlink /tmp Deps & Spawn ALL`):** Prepare shared `/tmp/<repo>-deps/node_modules` (`if package.json exists`), add `.herdr-orch/` to `<repo>/.git/info/exclude`, create worktrees + symlink `node_modules` from `/tmp`, copy `.herdr-orch/` (`user-request.md`, `brief-<slug>.md`, `inputs/`) into each worktree, and launch ALL worker terminals.
4. **Idle-First Worker Reuse:**
   - Check `hc ls --json` first. If a live idle/done worker already sits in matching clean project/worktree context, reuse it via `hc send --if idle <worker> "<new task>"` instead of spawning duplicates (`skipping workers whose Ctrl+C finished`).

---

## 2. Mode Selection & Workspace Isolation

1. **Plan Is Optional (`Direct Build Default`):**
   - Clear feature/UI slices -> **`agy-worker`** (`agy --dangerously-skip-permissions`).
   - High-risk refactors, audits, or ambiguous architecture -> **`agy-planner`** (`agy --mode plan --dangerously-skip-permissions`).
2. **Dynamic Worktree Isolation (`Native Git + /tmp Symlinks`):**
   - Run `git -C "<repo>" rev-parse --is-inside-work-tree`:
     - **True (`code edits`):**
       1. Dynamically create `<repo>/.herdr-orch/wt-<slug>` on branch `orch/<slug>` for as many clean slices (`<= MAX_SAFE`) as needed. Append `.herdr-orch/` to `<repo>/.git/info/exclude` if missing so worktree `.herdr-orch/` artifacts stay invisible to `git status` and CI pushes.
       2. Ignore unrelated dirty untracked files; pause only if dirty **tracked** edits overlap an assigned slice.
       3. Share untracked env/deps without bloating `/home`: copy `.env*` / `local.properties` if present; for JS/RN repos ensure shared `/tmp/${REPO_KEY}-deps/node_modules` exists once and run `ln -sfn "/tmp/${REPO_KEY}-deps/node_modules" "<wt>/node_modules"` (`0 MB` in `/home`).
     - **False or read-only research tasks:** Pass `<cwd>` directly and assign distinct `.herdr-orch/<slug>.md` filenames.

---

## 3. Headless Launch, Brief Prep & Startup Gates

1. **Canonical Headless Launcher (`hc run --bg` with Templates):**
   - Copy `<repo>/.herdr-orch/{user-request.md,brief-<slug>.md,plan-<slug>.md,inputs/}` into `<worker-cwd>/.herdr-orch/` so `agy-worker` / `agy-planner` templates access everything inside `--cwd` without needing dynamic `--add-dir`.
   - Launch each worker (`adding --outlive-parent when HC_TERMINAL_ID is empty`):
     ```bash
     hc run --bg --json --name "<slug>" --cwd "<worker-cwd>" agy-worker \
       "WORKER_NAME=<slug> PARENT_ID=${HC_TERMINAL_ID:-}. Read .herdr-orch/brief-<slug>.md BEFORE coding (treat its pinned clues as fast starting hints) and execute inside <worker-cwd>."
     ```
     *(Use `agy-planner` template when spawning planners.)*
   - **Mandatory Zero-Compression Brief Prep:** Archive full verbatim prompt in `.herdr-orch/user-request.md`; embed the worker's full verbatim requirements + Turn-1 map clues inside `brief-<slug>.md`, plus:
     - Pinned file slice, CBM helper names + line hints (`never a cage`), and `SKILL.md` path (`never copy full skill folders`).
     - Extracted `Repo Guardrails` (`from AGENTS.md`, superseding static `w1-w3` or concurrent `npm test` rules; never call `index_repository` inside worktrees).
     - Balanced Read Hygiene (`cohesive 150-400 line slices`, `rg -n -m 5`, escape hatch to inspect `.herdr-orch/user-request.md` or implicated `node_modules` symbols if needed).
     - Wrapper-First Root Rule (`fix shared wrapper before patching leaf components`).
     - Verification & Clean Commit Guard: *"Run ONLY lightweight syntax checks (`npx tsc --noEmit` in `/tmp` or lint). Never run full `npm test`, `jest`, or `./gradlew` concurrently. Commit clean changes on `orch/<slug>` before reporting DONE."*
     - Tiny `5-10` line receipt written to `.herdr-orch/<slug>.md` (`Status`, `Verification`, `Contract`/`Blockers`).
2. **Clear Folder-Trust Dialog & Verify `first_message.sent` (`hc` Readiness Gate):**
   - Wait `2-3s` after spawning all workers, then inspect `hc ls --json` and `hc get <slug> --json`.
   - If `status == "blocked"` and `hc read --lines 25 <slug>` shows `"Do you trust"`, run `hc keys <slug> enter` and confirm `hc ls --json` flips to `"working"`.
   - Always check `first_message.sent` via `hc get <slug> --json`: if `false` (for example cleared trust blocked auto-delivery), send the pointer task once via `hc send <slug> "..."`.

---

## 4. Non-Blocking Supervision & Two-Way Communication

1. **Zero-Polling Event Wait (`NEVER Poll hc ls in Sleep Loops`):**
   - **Strict Prohibition:** Never run `while sleep` loops checking `hc ls`.
   - Pick the matching blocking wait:
     - **When `$HC_TERMINAL_ID` is non-empty (`children` linked):** Run ONE `hc wait --children any --timeout 180 --json`.
     - **When `$HC_TERMINAL_ID` is empty (`--outlive-parent` workers):** Run parallel background `hc wait <slug> --timeout 180 --json` (`<= 4` workers) OR ONE `hc events --json` stream (`5+` workers) stopping when any worker status changes out of `"working"` (`idle`, `done`, `blocked`, `error`, or `finished`).
   - Re-arm `hc wait` cleanly if `180s` timeout checks in while workers remain active.
   - Give the user a short status line (`"Launched N workers in Herdr; check anytime via hc ls or hc attach <name>"`) and end your turn cleanly.
2. **Two-Way Steering, Input Staging & Plan-to-Build Handoff:**
   - Main -> Worker: `hc send --if idle <worker> "<decision / follow-up>"`
   - Worker -> Main: Delivered via `<hc from="...">...</hc>` when `PARENT_ID` is set, OR via `<wt>/.herdr-orch/<slug>.md` + status change.
   - Never forward raw full worker transcripts across siblings.
   - For **Plan -> Build**, `agy-planner` writes `.herdr-orch/plan-<slug>.md` starting with a `<= 20` line `## EXECUTIVE SUMMARY & BOSS DECISIONS` header; Main reads only top 25 lines and passes `.herdr-orch/plan-<slug>.md` path to builders.

---

## 5. Boss Protection IQ Filter & Serial Verification

1. **2-Tier Escalation Filter:** Read `<wt>/.herdr-orch/<slug>.md` + `hc read --lines 40 <worker>`.
   - **Tier 1 (Routine code/naming/import/lint choices):** Resolve autonomously via `hc send <worker> "..."`.
   - **Tier 2 (Auth, schema, destructive, UI/product fork):** Pause worker and ask the user with crisp options.
2. **Fast Audit, Serial `cloud_verify.sh` (`1` Worktree at a Time) & Auto-Retry:**
   - Audit `<wt>/.herdr-orch/<slug>.md` and `git -C "<wt>" diff --stat`. Auto-retry up to `2` rounds via `hc send` if syntax checks or receipts fail.
   - Verify completed worktrees strictly **one at a time**:
     ```bash
     bash ~/.gemini/config/skills/cloud-android-deploy/scripts/cloud_verify.sh --auto-push "<wt>"
     ```
     - `cloud_verify.sh` resolves common repo root (`reusing /tmp/<repo>-deps/node_modules`), wipes `/tmp/<repo>-verify` clean every run (`preventing cross-worktree ghost files`), runs serial `tsc` + capped `jest` (`--max-old-space-size=1024`), and offloads Kotlin/Gradle or `RED` Cloud Shell load to GitHub Actions on `orch/<slug>`.
   - Keep idle workers alive until Boss approves merge to `main`/`master` and `1x` post-merge full test + APK/bundle verification passes cleanly.

---

## 6. Multi-Gmail Quota Recovery (`Safe Concurrent Re-Spawn`)

If `hc read <worker>` shows API quota exhaustion / rate-limit failure:
1. Never destroy `<wt>` or discard commits (`orch/<slug>` commits remain intact on disk).
2. If you want an in-place refresh after updating global credentials on disk, `/reload-auth` can reload active sessions; otherwise switch account on disk cleanly (`Ctrl+C` -> `agy-auth switch <alias>`).
3. **Critical Concurrent Rule:** Because `hc` closes a direct `agy` PTY on ordinary `Ctrl+C` exit (`hc` manual: ordinary exits remain final) AND `agy -c` picks whichever conversation across all parallel workers updated most recently, re-spawn cleanly in `<wt>` using `hc run --bg --name <slug>-r2 --cwd <wt> agy-worker` instructing it to read `.herdr-orch/brief-<slug>.md`, `.herdr-orch/<slug>.md`, and `git -C <wt> status/diff` (`or pass explicit --conversation <id>` if recorded).

---

## 7. Zero-Token Git Check, Preview, Phone Deploy & Cleanup

1. **Strict Merge & Device Gate:** Workers NEVER merge to `main` and NEVER call `deploy_phone.sh` or `adb install`. Orchestrator never merges without explicit Boss approval.
2. **Two Safe Preview / Install Modes:**
   - **Web Preview Mode:** Track server PIDs in `<repo>/.herdr-orch/.preview-pid`; stop previous preview cleanly (`kill -TERM "$pid" 2>/dev/null; sleep 1; kill -KILL "$pid" 2>/dev/null || true`) and stagger ports (`5174`, `5175`...).
   - **Mobile APK Preview / Cumulative Install Gate:** Before building/installing, check `git merge-base --is-ancestor main <branch>` + `.herdr-orch/.installed` (`<branch>@<short_sha>|<mode>`). Build `1x` via `android-apk.yml` or `codespace_build_deploy.sh` and deploy silently from Main via `deploy_phone.sh`.
3. **Non-Destructive Full Cleanup (`Local + CI Branches`):**
   - Never run `hc kill` or `git worktree remove` on unmerged work without user approval.
   - After Boss merge or explicit discard: stop `.preview-pid`, run `hc kill <worker>; hc rm <worker>`, remove worktree (`git worktree remove "<wt>"`), delete local branch (`git branch -D "orch/<slug>" 2>/dev/null || true`), and delete any CI-pushed temporary remote branch (`git push origin --delete "orch/<slug>" 2>/dev/null || true`).
