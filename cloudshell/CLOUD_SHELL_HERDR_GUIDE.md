# Cloud Shell Herdr Case 3 (`herdr` Visual Tabs + `CBM` + `5-10+` Workers) Guide

## 1. Fresh Cloud Shell One-Command Setup

```bash
git clone https://github.com/meabhisheksoni/cloud-shell-vault.git "$HOME/cloud-shell-vault" && bash "$HOME/cloud-shell-vault/setup.sh" && source ~/.bashrc
```

Run deep verification afterward (`checks hc templates, CBM CLI, cold gateway, and live RAM`):

```bash
bash ~/cloud-shell-vault/cloudshell/doctor.sh --deep
```

---

## 2. Starting Main Agent (`herdr` + `agy` Recommended vs Headless `hc`)

- **`herdr` TUI + `agy` (`Recommended`):** Run `herdr` in Cloud Shell (`or agy-orch`), then start `agy` inside its workspace pane (`HERDR_ENV=1`; `agy` is aliased permanently in `~/.bashrc` to include `--dangerously-skip-permissions`). Workers launched by `/herdr-orchestrator` open as **Option A tabs inside the active workspace** and appear live in the **top tab bar and bottom-left `agents` sidebar**.
- **Headless `hc` Fallback (`HC_HEADLESS=1 agy-orch` or bare `agy` with no `herdr` server):** Launches background `hc` workers monitored via `hc ls`, `hc read`, and `hc attach`.

---

## 3. Watching & Steering Live Workers

Inside **`herdr`** (`0.9.5+`):

```bash
herdr agent list                                  # Live JSON state of all worker agents
herdr pane read <pane_id> --source recent-unwrapped --lines 40
workmode                                          # Keep Cloud Shell awake during sprints (turn off with workmode-off)
```

Or click any worker tab at the top / agent in the bottom-left **`agents`** sidebar (`Ctrl+B` navigation in TUI). Working agents animate a rotating braille spinner (`⠋..⠏` via `~/.gemini/herdr-spinner.py` and the `$spin` sidebar token) that clears automatically on `idle`/`done`/`blocked` (`run agy-spinner start|stop|status to inspect or toggle manually`). If running in headless `hc` fallback mode instead: `hc ls`, `hc read <slug>`, `hc attach <slug>`.

---

## 4. Adaptive Uncapped Scaling & GitHub Actions Verification

- `herdr-orchestrator` computes `MAX_SAFE = floor((MEM_AVAIL_MB - 400) / 400)` from live `/proc/meminfo` (`400 MB OS reserve + ~354-400 MB per agy`).
- On `7.8 GB` Cloud Shell (`~7.2 GB` free), `5` to `15` parallel workers run without any artificial cap (`falling back to Track 0 single session if MEM_AVAIL_MB < 800 MB`, while `cloud_verify.sh` auto-offloads heavy tests when free RAM drops below `1500 MB`).
- Workers run syntax checks only and commit cleanly on `orch/<slug>`.
- Main runs `cloud_verify.sh` sequentially `1` worktree at a time (`enforced at PATH level by ~/.local/bin/cs-heavy-guard` + live `/proc/stat` CPU & `HEAVY_PROCS >= 1` immediate GitHub Actions offload + workflow/test_only auto-detection), closes finished worker tabs cleanly once verified to free `~400 MB` RAM each, and cleans remote `orch/<slug>` branches after Boss merge.

---

## 5. Multi-Gmail Quota Recovery (`agy-auth` + `/reload-auth`)

1. If switching credentials in-place after updating disk tokens: run `/reload-auth`.
2. If an `agy` worker exits on `Ctrl+C` (`ordinary exits finish direct PTYs`), run `agy-auth switch <alias>`, then let Main respawn inside the intact worktree pointing explicitly to `.herdr-orch/brief-<slug>.md` + `git diff` (avoiding bare `agy -c` picking another concurrent worker's global conversation).

---

## 6. Headless Auth Runtime Check (First Live Test on Cloud Shell)

After running `setup.sh`, verify on live Cloud Shell once that file fallback credential sync works cleanly without D-Bus hangs:

```bash
agy-auth list
python3 ~/.gemini/config/plugins/reload-auth/reload_auth.py
```

---

## 7. Connecting from Windows `herdr-app` Desktop (`Settings -> Machines`)

Windows `cloudshell-ssh.ps1` syncs every Cloud Shell alias (`cssh<name>`) into `~/.ssh/cloudshell_hosts.conf` backed by `local-pc/cloudshell-proxy.py` (`Google Cloud SDK WebSocket stdio bridge`). Run `cssh<name> -Wake` if cold, then open `herdr-app` -> **Settings -> Machines -> Add a machine** and click **Add** next to `cssh<name>` (`connects directly over SSH to ~/.local/bin/herdr-core connect`; disconnect or `hc machine rm cssh<name>` when idle to freeze your `50h/week` Cloud Shell quota).
