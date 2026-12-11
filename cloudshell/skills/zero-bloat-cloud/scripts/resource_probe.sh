#!/usr/bin/env bash
# ==============================================================================
# Live Cloud Shell CPU, RAM, Swap, and Disk Admission Auditor
# Outputs GREEN / AMBER / RED without touching /home disk.
# Modes:
#   default : prints human-readable audit report and exits 0
#   --env   : prints shell-safe KEY=VALUE metrics and exits 0
#   --check : exits 0 (GREEN), 1 (AMBER), or 2 (RED)
# ==============================================================================
set -euo pipefail

MODE="report"
case "${1:-}" in
  --env) MODE="env" ;;
  --check) MODE="check" ;;
  ""|--report) MODE="report" ;;
  *) echo "Usage: resource_probe.sh [--report|--env|--check]" >&2; exit 2 ;;
esac

CORES=$(nproc 2>/dev/null || echo 2)
LOAD1=$(awk '{print $1}' /proc/loadavg 2>/dev/null || echo "0.00")
LOAD5=$(awk '{print $2}' /proc/loadavg 2>/dev/null || echo "0.00")

sample_cpu_pct() {
  [ -r /proc/stat ] || { echo 0; return; }
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat || { echo 0; return; }
  sleep 0.15 2>/dev/null || sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat || { echo 0; return; }
  local idle1=$((i1 + w1)) idle2=$((i2 + w2))
  local tot1=$((u1 + n1 + s1 + idle1 + q1 + sq1 + st1))
  local tot2=$((u2 + n2 + s2 + idle2 + q2 + sq2 + st2))
  local dtot=$((tot2 - tot1)) didle=$((idle2 - idle1))
  if [ "$dtot" -gt 0 ]; then
    echo $(( (100 * (dtot - didle)) / dtot ))
  else
    echo 0
  fi
}

CPU_PCT=$(sample_cpu_pct)
RUNQ=$(awk '/^procs_running / {print $2}' /proc/stat 2>/dev/null || echo 1)
MEM_TOTAL_MB=$(awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 0)
MEM_AVAIL_MB=$(awk '/^MemAvailable:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || true)
[ -z "$MEM_AVAIL_MB" ] && MEM_AVAIL_MB=$(awk '/^MemFree:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || true)
MEM_AVAIL_MB=${MEM_AVAIL_MB:-0}
SWAP_MB=$(awk '/^SwapTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || true)
SWAP_MB=${SWAP_MB:-0}
HOME_FREE_PCT=$(df /home 2>/dev/null | awk 'NR==2 {gsub(/%/,"",$5); print 100 - $5}' || echo 100)
TMP_FREE_MB=$(df -m /tmp 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)
# Match active test/compiler runtimes without self-matching grep/probe wrappers
HEAVY_PROCS=$(ps -eo args= 2>/dev/null | grep -E '(^|/)(node.*(jest|vitest|tsc)|jest|vitest|GradleDaemon|GradleWrapperMain|KotlinCompileDaemon|kotlinc|cargo|rustc)([[:space:]]|$)' | grep -vcE 'resource_probe|cloud_verify|cs-heavy-guard|grep |pgrep ' || true)
HEAVY_PROCS=${HEAVY_PROCS:-0}

LOCK_BUSY=0
if command -v flock >/dev/null 2>&1; then
  if ! (exec 8>"/tmp/cs-heavy-verify.lock" && flock -n 8) 2>/dev/null; then
    LOCK_BUSY=1
  fi
fi

CPU_RED=$(awk -v l="$LOAD1" -v c="$CORES" -v p="$CPU_PCT" 'BEGIN {print (l >= c * 1.8 || p >= 85) ? 1 : 0}')
CPU_AMBER=$(awk -v l="$LOAD1" -v c="$CORES" -v p="$CPU_PCT" 'BEGIN {print (l >= c * 1.0 || p >= 65) ? 1 : 0}')

STATUS="GREEN"
CODE=0
REASON="Healthy CPU, RAM, and disk"

if [ "$HOME_FREE_PCT" -lt 15 ] || [ "$TMP_FREE_MB" -lt 1024 ] || [ "$MEM_AVAIL_MB" -lt 1500 ] || [ "$CPU_RED" -eq 1 ]; then
  STATUS="RED"
  CODE=2
  REASON="High CPU (${CPU_PCT}%)/RAM pressure or low disk (offload heavy tests/builds to GitHub Actions or Codespaces)"
elif [ "$HOME_FREE_PCT" -lt 35 ] || [ "$MEM_AVAIL_MB" -lt 2500 ] || [ "$CPU_AMBER" -eq 1 ] || [ "$HEAVY_PROCS" -ge 1 ] || [ "$LOCK_BUSY" -eq 1 ]; then
  STATUS="AMBER"
  CODE=1
  REASON="Active compiler/test (${HEAVY_PROCS} heavy) or moderate pressure (serialize or offload to GitHub Actions)"
fi

if [ "$MODE" = "env" ]; then
  printf "RES_STATUS=%s\n" "$STATUS"
  printf "RES_CODE=%d\n" "$CODE"
  printf "RES_CORES=%s\n" "$CORES"
  printf "RES_LOAD1=%s\n" "$LOAD1"
  printf "RES_CPU_PCT=%s\n" "$CPU_PCT"
  printf "RES_RUNQ=%s\n" "$RUNQ"
  printf "RES_MEM_TOTAL_MB=%s\n" "$MEM_TOTAL_MB"
  printf "RES_MEM_AVAIL_MB=%s\n" "$MEM_AVAIL_MB"
  printf "RES_SWAP_MB=%s\n" "$SWAP_MB"
  printf "RES_HOME_FREE_PCT=%s\n" "$HOME_FREE_PCT"
  printf "RES_TMP_FREE_MB=%s\n" "$TMP_FREE_MB"
  printf "RES_HEAVY_PROCS=%s\n" "$HEAVY_PROCS"
  printf "RES_LOCK_BUSY=%s\n" "$LOCK_BUSY"
  exit 0
fi

if [ "$MODE" = "check" ]; then
  exit "$CODE"
fi

echo "=== [Cloud Shell Resource Audit] ==="
echo "CPU Cores     : $CORES vCPU | Live CPU: ${CPU_PCT}% | RunQ: $RUNQ | Load Avg (1m/5m): $LOAD1 / $LOAD5"
echo "Memory        : ${MEM_AVAIL_MB} MB available / ${MEM_TOTAL_MB} MB total | Swap: ${SWAP_MB} MB"
echo "Disk Space    : /home ${HOME_FREE_PCT}% free | /tmp ${TMP_FREE_MB} MB free"
echo "Active Heavy  : $HEAVY_PROCS process(es) (jest/vitest/tsc/gradle/kotlinc/cargo) | LockBusy: $LOCK_BUSY"
echo "Audit Status  : $STATUS ($REASON)"
exit 0
