#!/usr/bin/env python3
"""Binary-safe OpenSSH ProxyCommand & Cloud Shell pre-warm bridge.

Connects Windows OpenSSH / herdr-app directly to Google Cloud Shell over
Google's authenticated WebSocket TCP relay (`wss://{web_host}/_cloudshell/tcp`)
without allocating a nested PTY or emitting any SDK log bytes on stdout.
"""

import hashlib
import os
import socket
import sys
import threading
import time
from pathlib import Path


def _isolate_binary_stdio():
    """Preserve raw binary stdout fd before any SDK import can write to fd 1."""
    if os.name == "nt":
        import msvcrt
        msvcrt.setmode(0, os.O_BINARY)
        msvcrt.setmode(1, os.O_BINARY)
    wire_out_fd = os.dup(1)
    os.dup2(2, 1)
    sys.stdout = sys.stderr
    return 0, wire_out_fd


def _attach_cloudsdk_paths(explicit_sdk_root=None):
    """Locate google-cloud-sdk/lib and third_party cleanly across installs."""
    candidates = []
    if explicit_sdk_root:
        candidates.append(Path(explicit_sdk_root))
    exe_path = Path(sys.executable).resolve()
    if len(exe_path.parents) >= 3:
        candidates.append(exe_path.parents[2])
    env_root = os.environ.get("CLOUDSDK_ROOT_DIR")
    if env_root:
        candidates.append(Path(env_root))
    local_app = os.environ.get("LOCALAPPDATA", "")
    if local_app:
        candidates.append(Path(local_app) / "Google" / "Cloud SDK" / "google-cloud-sdk")

    for root in candidates:
        lib_dir = root / "lib"
        if lib_dir.is_dir():
            tp_dir = lib_dir / "third_party"
            if tp_dir.is_dir() and str(tp_dir) not in sys.path:
                sys.path.insert(0, str(tp_dir))
            if str(lib_dir) not in sys.path:
                sys.path.insert(0, str(lib_dir))
            return str(root)
    raise RuntimeError("Could not locate google-cloud-sdk/lib directory.")


def _parse_args(argv):
    opts = {
        "account": "",
        "sdk_root": "",
        "mode": "proxy",
        "ensure_key": True,
    }
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--account" and i + 1 < len(argv):
            opts["account"] = argv[i + 1].strip()
            i += 2
        elif arg == "--sdk-root" and i + 1 < len(argv):
            opts["sdk_root"] = argv[i + 1].strip()
            i += 2
        elif arg == "--resolve-user":
            opts["mode"] = "resolve-user"
            i += 1
        elif arg == "--wake":
            opts["mode"] = "wake"
            i += 1
        elif arg == "--no-key":
            opts["ensure_key"] = False
            i += 1
        else:
            i += 1
    return opts


def _should_authorize(account, ttl_seconds=1200):
    """Throttle AuthorizeEnvironment calls to once per 20 minutes per account."""
    stamp_dir = Path.home() / ".cloudshell"
    stamp_dir.mkdir(parents=True, exist_ok=True)
    key = hashlib.sha256((account or "default").encode("utf-8")).hexdigest()[:12]
    stamp_file = stamp_dir / f"auth-stamp-{key}.txt"
    now = time.time()
    try:
        if stamp_file.exists() and (now - float(stamp_file.read_text(encoding="utf-8").strip())) < ttl_seconds:
            return False
    except Exception:
        pass
    try:
        stamp_file.write_text(str(now), encoding="utf-8")
    except Exception:
        pass
    return True


class _DummyArgs:
    """Minimal Cloud SDK args shim accepted by util.PrepareEnvironment helpers."""

    def __init__(self, authorize=False):
        self.force_key_file_overwrite = False
        self.ssh_key_file = None
        self.authorize_session = authorize

    def IsKnownAndSpecified(self, name):
        return name == "authorize_session" and bool(self.authorize_session)


def _bind_account(account):
    """Scope gcloud credentials strictly to this process without mutating global config."""
    os.environ["CLOUDSDK_CORE_ACCOUNT"] = account
    os.environ["CLOUDSDK_CORE_DISABLE_PROMPTS"] = "1"
    from googlecloudsdk.core import properties
    properties.VALUES.core.account.Set(account)
    env_ca = os.environ.get("SSL_CERT_FILE") or os.environ.get("REQUESTS_CA_BUNDLE")
    if env_ca and Path(env_ca).is_file() and not properties.VALUES.core.custom_ca_certs_file.Get():
        properties.VALUES.core.custom_ca_certs_file.Set(env_ca)


def _ensure_environment(util, apis, account, ensure_key=True):
    """Ensure VM is running, SSH key is registered if supported, and auth is fresh."""
    _bind_account(account)
    (Path.home() / ".ssh").mkdir(mode=0o700, exist_ok=True)

    args = _DummyArgs(authorize=_should_authorize(account))
    if ensure_key:
        try:
            conn = util.PrepareEnvironment(args)
        except Exception:
            conn = util.PrepareEnvironmentNoKey(args)
    else:
        conn = util.PrepareEnvironmentNoKey(args)

    if args.authorize_session:
        try:
            util.AuthorizeEnvironment()
        except Exception:
            pass
    return conn


def _connect_direct_with_banner(host, port, timeout_s=3.0):
    """Connect directly to Cloud Shell sshHost:sshPort and verify SSH banner arrives."""
    if not host or not port:
        raise RuntimeError("No direct sshHost/sshPort returned.")
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.settimeout(timeout_s)
    try:
        sock.connect((host, int(port)))
        first_chunk = sock.recv(256)
        if not first_chunk or not first_chunk.startswith(b"SSH-"):
            raise RuntimeError(f"Direct {host}:{port} did not emit an SSH banner.")
        sock.settimeout(None)
        return sock, first_chunk
    except Exception:
        try:
            sock.close()
        except Exception:
            pass
        raise


def _connect_tunnel_with_banner(CloudShellTunnel, web_host, jwt, port, timeout_s=6.0):
    """Start local WebSocket bridge on an ephemeral port and verify SSH banner arrives."""
    tunnel = CloudShellTunnel(
        host=web_host,
        jwt=jwt,
        remote_port=port,
        local_port=0,
        log_errors_as_debug=True,
    )
    tunnel.Start()
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.settimeout(timeout_s)
    try:
        sock.connect(("127.0.0.1", tunnel.local_port))
        first_chunk = sock.recv(256)
        if not first_chunk or not first_chunk.startswith(b"SSH-"):
            raise RuntimeError(f"Port {port} did not emit an SSH banner.")
        sock.settimeout(None)
        return tunnel, sock, first_chunk
    except Exception:
        try:
            sock.close()
        except Exception:
            pass
        try:
            tunnel.Stop()
        except Exception:
            pass
        raise


def _write_all(fd, data):
    view = memoryview(data)
    written = 0
    while written < len(view):
        written += os.write(fd, view[written:])


def _pump_stdio_socket(wire_in_fd, wire_out_fd, sock, first_chunk):
    """Relay raw bidirectional SSH bytes cleanly until stdin EOF or WebSocket close."""
    done = threading.Event()
    _write_all(wire_out_fd, first_chunk)

    def in_to_sock():
        try:
            while not done.is_set():
                data = os.read(wire_in_fd, 65536)
                if not data:
                    break
                sock.sendall(data)
        except Exception:
            pass
        finally:
            try:
                sock.shutdown(socket.SHUT_WR)
            except Exception:
                pass
            done.set()

    def sock_to_out():
        try:
            while not done.is_set():
                data = sock.recv(65536)
                if not data:
                    break
                _write_all(wire_out_fd, data)
        except Exception:
            pass
        finally:
            done.set()

    t_in = threading.Thread(target=in_to_sock, daemon=True)
    t_out = threading.Thread(target=sock_to_out, daemon=True)
    t_in.start()
    t_out.start()
    while not done.wait(0.25):
        pass
    try:
        sock.close()
    except Exception:
        pass


def main():
    opts = _parse_args(sys.argv[1:])
    if opts["mode"] == "proxy":
        wire_in_fd, wire_out_fd = _isolate_binary_stdio()
    else:
        wire_in_fd, wire_out_fd = 0, 1

    if not opts["account"]:
        sys.stderr.write("ERROR: --account <email> is required.\n")
        return 2

    try:
        _attach_cloudsdk_paths(opts["sdk_root"] or None)
        from googlecloudsdk.api_lib.util import apis
        from googlecloudsdk.command_lib.cloud_shell import util
        from googlecloudsdk.command_lib.cloud_shell.tunnel import CloudShellTunnel

        if opts["mode"] == "resolve-user":
            _bind_account(opts["account"])
            client = apis.GetClientInstance("cloudshell", "v1")
            messages = apis.GetMessagesModule("cloudshell", "v1")
            env = client.users_environments.Get(
                messages.CloudshellUsersEnvironmentsGetRequest(name=util.DEFAULT_ENVIRONMENT_NAME)
            )
            os.write(wire_out_fd, ((env.sshUsername or "").strip() + "\n").encode("utf-8"))
            return 0

        conn = _ensure_environment(util, apis, opts["account"], ensure_key=opts["ensure_key"])
        if opts["mode"] == "wake":
            os.write(
                wire_out_fd,
                f"READY user={conn.user} web_host={conn.web_host} key={conn.key or ''}\n".encode("utf-8"),
            )
            return 0

        tunnel = None
        sock = None
        first_chunk = b""
        errors = []

        # Route 1: Direct TCP to ephemeral Cloud Shell host:port (typically :6000, <0.5s, proxy-immune)
        if conn.host and conn.port:
            try:
                sock, first_chunk = _connect_direct_with_banner(conn.host, conn.port)
            except Exception as exc:
                errors.append(f"direct({conn.host}:{conn.port}): {exc}")

        # Route 2 & 3: Authenticated CloudShell WebSocket tunnel fallback (:2222 noauth, then :22 key)
        if not sock:
            if not conn.web_host:
                raise RuntimeError(f"Cloud Shell direct connect failed ({'; '.join(errors)}) and web_host unavailable.")
            jwt = util.GenerateAccessToken()
            for remote_port in (2222, 22):
                try:
                    tunnel, sock, first_chunk = _connect_tunnel_with_banner(
                        CloudShellTunnel, conn.web_host, jwt, remote_port
                    )
                    break
                except Exception as exc:
                    errors.append(f"wss({remote_port}): {exc}")

        if not sock:
            raise RuntimeError("Cloud Shell SSH connect failed: " + " | ".join(errors))

        try:
            _pump_stdio_socket(wire_in_fd, wire_out_fd, sock, first_chunk)
        finally:
            if tunnel:
                try:
                    tunnel.Stop()
                except Exception:
                    pass
        return 0
    except Exception as exc:
        sys.stderr.write(f"[cloudshell-proxy] {exc}\n")
        return 1


if __name__ == "__main__":
    sys.exit(main())
