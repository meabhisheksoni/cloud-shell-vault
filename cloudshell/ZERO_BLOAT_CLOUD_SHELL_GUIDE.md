# 🛡️ Google Cloud Shell Zero-Bloat & Storage Conservation Guide
### *The 0.01% Developer Architecture for Extreme 4.8 GB Disk Constraints*

---

## 🎯 Executive Overview

Google Cloud Shell provides a persistent `$HOME` directory mounted on a network persistent disk (`/dev/disk/by-id/google-home-part1`) strictly capped at **4.8 GB**.

Meanwhile, the container root (`/`) and temporary scratch space (`/tmp`) reside on an **ephemeral overlay filesystem (`overlayfs`) with 11 GB – 20+ GB of high-speed scratch space**.

### The Golden Invariant
> **"Never let any build tool, compiler, or package manager write intermediate objects or download caches to `/home`. All build bloat must be redirected to the 11+ GB ephemeral `/tmp` partition, and only finished release deliverables should reside in `/home`."**

---

## 📊 Filesystem Asymmetry: The Cloud Shell Secret

```text
Filesystem                         Size  Used Avail Use% Mounted on
overlay                            119G  108G   11G  91% /        <-- Ephemeral container root & /tmp (11+ GB FREE)
/dev/disk/by-id/google-home-part1  4.8G  3.2G  1.4G  70% /home    <-- Network Persistent Disk (CRITICAL BOTTLENECK)
```

1. **Persistent `$HOME` (`/home/<user>`)**:
   - Persists across VM restarts and session teardowns.
   - Strictly capped at 4.8 GB. Cannot be expanded.
   - Intended **only** for: Source code, Git repositories, configuration files, and final release artifacts (`.exe`, `.apk`, `.zip`).
2. **Ephemeral `/tmp` (`/tmp`)**:
   - Resides on the 11+ GB container overlay.
   - **Does NOT count against your 4.8 GB quota.**
   - Wiped automatically when the Cloud Shell session terminates or reboots.
   - Perfect for: Compiler intermediate caches, `.o` objects, `target/` directories, `npm_cache`, Python wheels, Gradle caches.

---

## 🧭 Multi-Stack Redirection Cheatsheet

| Tech Stack | Default Bloat in `$HOME` | Size | Ephemeral Redirection Override | Lean Compiler Directive |
| :--- | :--- | :--- | :--- | :--- |
| **Rust** | `target/debug/` | 1.5–3.5 GB | `export CARGO_TARGET_DIR="/tmp/cargo-target"` | `CARGO_INCREMENTAL=0`<br>`RUSTFLAGS="-C debuginfo=0 -C strip=symbols"` |
| **Node / Web** | `node_modules/`, `.npm/` | 0.8–2.5 GB | `export npm_config_cache="/tmp/npm-cache"`<br>`export NEXT_CACHE_DIR="/tmp/next-cache"` | `npm install --prefer-offline --no-audit --omit=optional`<br>`npx tsc --noEmit` (check-only) |
| **Python** | `.venv/`, `~/.cache/pip` | 0.5–2.0 GB | `export PIP_NO_CACHE_DIR=1`<br>`export PYTHONPYCACHEPREFIX="/tmp/pycache"` | `python3 -m venv /tmp/venv`<br>`pytest -o cache_dir=/tmp/pytest` |
| **Go** | `~/go/pkg/mod`, `.cache/` | 1.0–3.0 GB | `export GOCACHE="/tmp/go-build"`<br>`export GOMODCACHE="/tmp/go-mod"` | `CGO_ENABLED=0 go build -ldflags="-s -w"` |
| **Android / Java** | `~/.gradle/`, `~/.m2/` | 2.5–6.0 GB | `export GRADLE_USER_HOME="/tmp/.gradle"`<br>`export ANDROID_USER_HOME="/tmp/.android"` | `gradle --no-daemon -Dorg.gradle.daemon=false`<br>`./gradlew --stop` |
| **C / C++** | `build/*.o`, `*.a` | 1.0–4.0 GB | `cmake -B /tmp/cmake-build -S .` | `-DCMAKE_BUILD_TYPE=Release`<br>`strip --strip-unneeded <binary>` |
| **Docker** | Layer caches | 2.0–10 GB | Multi-stage `scratch` / `distroless` | `docker system prune -af --volumes` |

---

## 🛠️ Concrete Example: Building a Windows App in C

If you are developing a native Windows application written in C inside Google Cloud Shell:

### ❌ The Naive Way (Fills your disk)
Running `gcc *.c -g` directly in `/home`:
- Emits massive debug symbols and `.o` files directly onto your persistent disk.
- Consumes 500 MB – 1.5 GB on `/home`.
- Leaves stale intermediate object files forever.

### ✅ The 0.01% Zero-Bloat Way
1. **Allocate Ephemeral Build Workspace**:
   ```bash
   BUILD_DIR="/tmp/c_build_$(date +%s)"
   mkdir -p "$BUILD_DIR"
   ```
2. **Cross-Compile with MinGW & Symbol Stripping (`-s`)**:
   ```bash
   x86_64-w64-mingw32-gcc -O2 -s -o "$BUILD_DIR/myapp.exe" src/*.c -mwindows
   ```
   - `-O2`: Production code optimization.
   - `-s`: **Strips all debug symbols** (turns a 40 MB binary into a crisp 400 KB `.exe`).
   - `-mwindows`: Native Windows GUI application subsystem.
   - Output lands in `/tmp`, taking **0 bytes from `/home`**.
3. **Headless Verification**:
   - Check code with `x86_64-w64-mingw32-gcc -fsyntax-only src/*.c` without needing a GUI.
4. **Harvest & Purge**:
   ```bash
   # Copy ONLY the final 400 KB executable to your project
   cp "$BUILD_DIR/myapp.exe" ./myapp.exe
   
   # Immediately wipe the temporary build directory
   rm -rf "$BUILD_DIR"
   ```
5. **Result**: Your persistent disk gains **only the 400 KB executable**, with zero leftover compiler bloat!

---

## ☁️ CI & Cloud Offload Engine (Heavy Builds)

Never attempt heavy cross-compilation (such as full Android SDKs or massive Electron monorepos) inside Cloud Shell's 4.8 GB VM. Use the free cloud runners:

1. **GitHub Actions via CLI (`gh`)**:
   ```bash
   # 1. Trigger remote workflow on GitHub's 14 GB runner
   gh workflow run build.yml
   gh run watch
   # 2. Download ONLY the packaged final release artifact
   gh run download -n release-app -d ./dist
   ```
2. **Google Cloud Build (`gcloud builds submit`)**:
   Cloud Shell includes **120 free build-minutes per day** on Google Cloud Build:
   ```bash
   gcloud builds submit --config=/tmp/cloudbuild.yaml .
   ```

---

## 🚀 Instant Diagnostic Utilities

Add these aliases to your `~/.bashrc` (pre-configured in this repository):
- **`diskprobe`**: Instantly inspect `/home` vs `/tmp` and classify disk exhaustion risk (Green, Amber, Red).
- **`diskpurge`**: Non-destructive emergency cleanup that purges `target/debug`, `~/.npm`, and `~/.cache/pip` without touching your code.
