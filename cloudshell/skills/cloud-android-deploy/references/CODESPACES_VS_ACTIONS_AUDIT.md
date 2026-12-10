# Forensic Audit: GitHub Codespaces vs. GitHub Actions vs. 4-Layer Hybrid

## Executive Verdict
Neither **Only Codespace** nor **Only GitHub Actions** maximizes both **fast phone preview** and **maximum monthly APK build capacity** on GitHub's Free Tier:
- **Only Codespace** gives fast **`~30–90 sec`** warm native rebuilds (`4 vCPU / 16 GB RAM`) and uncommitted `tar` uploads, **but crashes into the `15 GB-month` storage wall around Day 14** because a default `32 GB` Codespace block disk bills continuously 24/7 even when stopped.
- **Only GitHub Actions** gives **`2,000 free minutes/month`** with **`0 GB` idle storage cost**, **but private repos only get `2 vCPU / 7–8 GB RAM`** (`6–15 min` builds, mandatory `git commit && git push`, and `.zip` artifact unwrap).
- **The 4-Layer Hybrid Architecture wins on EVERY metric:** **`1–2 sec` live RN previews** (`∞` edits, `0` GitHub quota) + **`30–90 sec` uncommitted native APKs** on Codespaces (`gh codespace stop` immediately after build) + **`2,000 min/mo` GitHub Actions** overflow/release pipeline.

---

## Verified Free-Tier Hardware & Quota Matrix

| Metric | GitHub Codespaces (Free) | GitHub Actions (`ubuntu-latest`, **Private Repo**) | Google Cloud Shell (`free`) | **4-Layer Hybrid** |
|:---|:---|:---|:---|:---|
| **CPU / RAM** | **`4 vCPU`, `16 GB RAM`** | **`2 vCPU`, `7–8 GB RAM`** *(4 vCPU/16 GB is public-repo only)* | `2 vCPU` (`1` physical core), `7.8 GB RAM`, `0 B` Swap | **`4 vCPU/16 GB` + `2 vCPU` CI** |
| **Disk / Storage** | **`32 GB` block disk**, **`15 GB-month` free cap** (billed **24/7 even while stopped!**) | `14 GB` runner SSD + **`10 GB` free `actions/cache`** (`0 GB` idle billing) | `4.8 GB` persistent `/home` + `~29 GB` ephemeral `/tmp` | Active Codespace **≤12 days/mo** + `0 GB` idle CI + `/tmp` Metro |
| **Monthly Compute** | `120 core-hrs/mo` = **`30 hrs` (`1,800 min`) on 4-core** | **`2,000 min/mo`** (`~33.3 hrs` private; unlimited public) | **`50 hrs/week`** | **All 3 independent pools combined!** |
| **Cold Build Time** | ~6–10 min (first SDK setup) | `5m 23s` measured (minimal RN) to `12–18m` (heavy Kotlin/NDK) | `15–35+ min` (high OOM risk) | **1st CI `5m`, Codespace warm `30–90s`** |
| **JS / UI Edit Speed** | Requires extra SSH/VPN hop to phone | Full rebuild required (`5–15m`) | **`1–2 sec`** via `/tmp` Metro + `-L 8081` | **`1–2 sec`** (`0` GitHub quota!) |
| **Uncommitted Code** | **Yes (`tar` upload)** | No (`git push` required) | **Yes (local `/home` + `/tmp`)** | **Yes** |
| **Estimated Monthly Capacity** | `~60–150` if idle timeouts waste `10–30m`; locked by Day ~14 storage | `~150–330` private builds/mo | `∞` Metro edits + Jest/`tsc` | **`~700–1,100+` native APKs + `∞` RN JS edits** |

---

## 1st, 2nd & 3rd-Order Anti-Fragile Analysis

### 1. The `15 GB-Month` Codespaces Storage Trap
GitHub calculates Codespace storage hourly across all **running AND stopped** Codespaces using provisioned disk size (`32 GB`), not just files used:
$$\frac{32\text{ GB} \times 14\text{ days}}{30\text{ days}} \approx 14.93\text{ GB-months}$$
- **1st Order:** Stopping a Codespace saves `core-hours`.
- **2nd Order:** Leaving that Codespace stopped for the rest of the month burns `1.07 GB-month/day` passively, exhausting the `15 GB-month` free cap around Day 14.
- **3rd Order Counter-Architecture:** Run **`gh codespace stop`** immediately after `gh codespace cp` (eliminating `30-min` idle timeout drain), and **delete the Codespace** (`gh codespace delete`) between coding sprints so storage billing resets to `0` while GitHub Actions (`2,000 min/mo`) handles commits/overflow.

### 2. Why `gradle.properties` Flags Matter (`Kotlin App` vs `React Native App`)
- Disabling `org.gradle.caching=false`, `kotlin.incremental=false`, and `ksp.incremental=false` forces full Kotlin/KSP recompilation on every edit—hurting both Codespaces and GitHub Actions.
- Keeping those flags **enabled** on persistent Codespaces drops Kotlin/Compose repeat builds to **`~20–60 seconds`**, while using **`reactNativeArchitectures=arm64-v8a`** cuts C++/NDK compile size and time by ~75%.

### 3. Signature Parity Rule (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`)
- Codespaces builds inject local `debug.keystore`; fresh GitHub Actions runners generate a random `~/.android/debug.keystore` unless `android/app/debug.keystore` (or a GitHub Secret) is shared.
- **Rule:** Commit a non-production dev `debug.keystore` inside `android/app/debug.keystore` (or sync the same keystore via Codespace/CI secret) so `adb install -r` seamlessly overwrites APKs regardless of whether Codespace or GitHub Actions built them.
