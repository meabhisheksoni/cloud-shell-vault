#!/usr/bin/env python3
"""Zero-bloat Herdr sidebar braille spinner daemon via pane.report_metadata."""
from __future__ import annotations

import argparse
import fcntl
import json
import os
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

FRAMES = ("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")
SOURCE_ID = "user:agy-spinner"
TOKEN_NAME = "spin"
TTL_MS = 1800
FRAME_INTERVAL = 0.16
IDLE_POLL = 1.0
WORK_POLL_EVERY = 3


def default_socket_path() -> str:
    env_sock = os.environ.get("HERDR_SOCKET_PATH", "").strip()
    if env_sock:
        return env_sock
    return str(Path.home() / ".config" / "herdr" / "herdr.sock")


def lock_path() -> Path:
    uid = os.getuid() if hasattr(os, "getuid") else "user"
    return Path(f"/tmp/herdr-spinner-{uid}.lock")


class HerdrSocketClient:
    """Persistent NDJSON Unix socket client with automatic reconnect."""

    def __init__(self, sock_path: str) -> None:
        self.sock_path = sock_path
        self.sock: socket.socket | None = None
        self.reader = None
        self.seq = 0
        self.use_cli_meta = False

    def close(self) -> None:
        if self.reader is not None:
            try:
                self.reader.close()
            except OSError:
                pass
            self.reader = None
        if self.sock is not None:
            try:
                self.sock.close()
            except OSError:
                pass
            self.sock = None

    def _ensure_conn(self) -> bool:
        if self.sock is not None:
            return True
        if not Path(self.sock_path).is_socket():
            return False
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.settimeout(2.0)
            s.connect(self.sock_path)
            self.sock = s
            self.reader = s.makefile("r", encoding="utf-8", errors="replace")
            return True
        except OSError:
            self.close()
            return False

    def rpc(self, method: str, params: dict) -> dict | None:
        if not self._ensure_conn():
            return None
        self.seq += 1
        payload = {
            "id": f"spin_{self.seq}",
            "method": method,
            "params": params,
        }
        raw = (json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8")
        try:
            assert self.sock is not None and self.reader is not None
            self.sock.sendall(raw)
            line = self.reader.readline()
            if not line:
                self.close()
                return None
            return json.loads(line)
        except (OSError, json.JSONDecodeError):
            self.close()
            return None

    def get_agents(self) -> list[dict] | None:
        resp = self.rpc("session.snapshot", {})
        if resp is not None and "error" not in resp:
            agents = _extract_agents(resp)
            if agents is not None:
                return agents
        for cmd in (["herdr", "api", "snapshot"], ["herdr", "agent", "list"]):
            try:
                out = subprocess.check_output(
                    cmd,
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=3,
                )
            except (OSError, subprocess.SubprocessError):
                continue
            try:
                agents = _extract_agents(json.loads(out))
                if agents is not None:
                    return agents
            except json.JSONDecodeError:
                parsed = _parse_agent_table(out)
                if parsed is not None:
                    return parsed
        return None

    def set_spinner(self, pane_id: str, frame: str | None) -> None:
        if not self.use_cli_meta:
            tokens = {TOKEN_NAME: frame} if frame is not None else {TOKEN_NAME: None}
            params: dict = {
                "pane_id": pane_id,
                "source": SOURCE_ID,
                "tokens": tokens,
            }
            if frame is not None:
                params["ttl_ms"] = TTL_MS
            resp = self.rpc("pane.report_metadata", params)
            if resp is not None and "error" not in resp:
                return
            if resp is not None and "error" in resp:
                err_msg = json.dumps(resp.get("error", ""))
                if "invalid" in err_msg.lower() or "method" in err_msg.lower():
                    self.use_cli_meta = True
                elif frame is not None:
                    return
            elif frame is not None:
                return

        cmd = ["herdr", "pane", "report-metadata", pane_id, "--source", SOURCE_ID]
        if frame is not None:
            cmd.extend(["--token", f"{TOKEN_NAME}={frame}", "--ttl-ms", str(TTL_MS)])
        else:
            cmd.extend(["--clear-token", TOKEN_NAME])
        try:
            subprocess.run(
                cmd,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2,
                check=False,
            )
        except (OSError, subprocess.SubprocessError):
            pass


def _extract_agents(obj: object) -> list[dict] | None:
    if not isinstance(obj, dict):
        return None
    if isinstance(obj.get("agents"), list):
        return obj["agents"]
    res = obj.get("result")
    if isinstance(res, dict):
        if isinstance(res.get("agents"), list):
            return res["agents"]
        snap = res.get("snapshot")
        if isinstance(snap, dict) and isinstance(snap.get("agents"), list):
            return snap["agents"]
    snap = obj.get("snapshot")
    if isinstance(snap, dict) and isinstance(snap.get("agents"), list):
        return snap["agents"]
    return None


def _parse_agent_table(text: str) -> list[dict] | None:
    rows: list[dict] = []
    for line in text.splitlines():
        parts = line.split()
        pane = next((p for p in parts if ":" in p and p.startswith("w")), None)
        if not pane:
            continue
        lower = {p.lower() for p in parts}
        state = "working" if "working" in lower else "idle"
        rows.append({"pane_id": pane, "state": state})
    return rows if rows else None


def acquire_singleton() -> object | None:
    lp = lock_path()
    fh = open(lp, "a+", encoding="utf-8")
    try:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        fh.close()
        return None
    fh.seek(0)
    fh.truncate()
    fh.write(f"{os.getpid()}\n")
    fh.flush()
    return fh


def daemonize() -> None:
    if os.fork() > 0:
        os._exit(0)
    os.setsid()
    if os.fork() > 0:
        os._exit(0)
    devnull = os.open(os.devnull, os.O_RDWR)
    for fd in (0, 1, 2):
        os.dup2(devnull, fd)
    if devnull > 2:
        os.close(devnull)


def run_loop(sock_path: str) -> int:
    client = HerdrSocketClient(sock_path)
    active_panes: set[str] = set()
    stopping = False

    def handle_stop(_signum: int, _frame: object) -> None:
        nonlocal stopping
        stopping = True

    signal.signal(signal.SIGTERM, handle_stop)
    signal.signal(signal.SIGINT, handle_stop)

    frame_idx = 0
    tick = 0
    working_panes: set[str] = set()
    missing_ticks = 0

    try:
        while not stopping:
            if tick % WORK_POLL_EVERY == 0 or not working_panes:
                agents = client.get_agents()
                if agents is None:
                    missing_ticks += 1
                    # Exit cleanly if Herdr server has stopped.
                    if not Path(sock_path).is_socket() and missing_ticks >= 3:
                        break
                    time.sleep(IDLE_POLL)
                    continue
                missing_ticks = 0
                next_working: set[str] = set()
                for ag in agents:
                    pid = ag.get("pane_id") or ag.get("pane")
                    st = (ag.get("state") or ag.get("status") or "").lower()
                    if pid and st == "working":
                        next_working.add(str(pid))

                for finished in sorted(active_panes - next_working):
                    client.set_spinner(finished, None)
                    active_panes.discard(finished)
                working_panes = next_working

            if not working_panes:
                tick = 0
                time.sleep(IDLE_POLL)
                continue

            glyph = FRAMES[frame_idx % len(FRAMES)]
            for pid in sorted(working_panes):
                client.set_spinner(pid, glyph)
                active_panes.add(pid)

            frame_idx += 1
            tick += 1
            time.sleep(FRAME_INTERVAL)
    finally:
        for pid in sorted(active_panes):
            client.set_spinner(pid, None)
        client.close()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Herdr working-agent braille spinner")
    parser.add_argument("--daemon", action="store_true", help="Detach and run in background")
    parser.add_argument("--stop", action="store_true", help="Stop running spinner daemon")
    args = parser.parse_args()

    if args.stop:
        lp = lock_path()
        if lp.exists():
            try:
                pid = int(lp.read_text(encoding="utf-8").strip())
                os.kill(pid, signal.SIGTERM)
            except (ValueError, OSError):
                pass
        return 0

    sock_path = default_socket_path()
    if not Path(sock_path).is_socket():
        return 0

    if args.daemon:
        # Check lock before forking so duplicate calls exit immediately with zero fork cost.
        probe = acquire_singleton()
        if probe is None:
            return 0
        probe.close()
        daemonize()

    lock_fh = acquire_singleton()
    if lock_fh is None:
        return 0
    try:
        return run_loop(sock_path)
    finally:
        try:
            lock_path().unlink(missing_ok=True)
        except OSError:
            pass
        lock_fh.close()


if __name__ == "__main__":
    sys.exit(main())
