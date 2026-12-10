# Cloud Shell Headless Herdr Case 3 (`hc` + `CBM` + `5-10+` Workers) Guide

## 1. Fresh Cloud Shell One-Command Setup

```bash
git clone https://github.com/meabhisheksoni/cloud-shell-vault.git "$HOME/cloud-shell-vault" && bash "$HOME/cloud-shell-vault/setup.sh" && source ~/.bashrc
```

Run deep verification afterward (`checks hc templates, CBM CLI, cold gateway, and live RAM`):

```bash
bash ~/cloud-shell-vault/cloudshell/doctor.sh --deep
```

---

## 2. Starting Main Agent (`agy-orch` vs Bare `agy`)

- **`agy-orch` (`Recommended`):** Runs `hc run agy`, giving Main a live `$HC_TERMINAL_ID`. Workers launched by Main receive `--parent` automatically, push live `<hc from="...">` replies back into Main, and support `hc wait --children all`.
- **Bare `agy` (`Also Supported`):** Works without `$HC_TERMINAL_ID`. Main launches workers with `--outlive-parent`, monitors via `hc wait` / `hc events --json`, and reads `.herdr-orch/<slug>.md` receipts.

---

## 3. Watching & Steering Live Headless Workers

Because Cloud Shell SSH has no GUI tabs (`herdr-app` skipped):

```bash
hc ls                  # Live table of all active/idle/blocked workers
hc read <slug>         # Print worker screen and scrollback
hc attach <slug>       # Jump interactively into worker terminal (Ctrl+\ detaches without killing)
workmode               # Keep Cloud Shell awake during multi-worker runs (turn off with workmode-off)
```

---

## 4. Adaptive Uncapped Scaling & GitHub Actions Verification

- `herdr-orchestrator` computes `MAX_SAFE = floor((MEM_AVAIL_MB - 1200) / 400)` from live `/proc/meminfo` (`~354-400 MB` per `agy` + `34.6 MB` gateway).
- On `7.8 GB` Cloud Shell (`~7.2 GB` free), `5` to `10+` parallel workers run without any artificial cap (`falling back to Track 0 single session if MEM_AVAIL_MB < 1600 MB`).
- Workers run syntax checks only and commit cleanly on `orch/<slug>`.
- Main runs `cloud_verify.sh` sequentially `1` worktree at a time (`wiping /tmp/<repo>-verify clean per run, symlinking /tmp/<repo>-deps/node_modules, offloading Kotlin & RED pressure to GitHub Actions`), then cleans remote `orch/<slug>` branches after Boss merge.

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
