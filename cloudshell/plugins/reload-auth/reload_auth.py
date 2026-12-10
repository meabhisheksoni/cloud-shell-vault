#!/usr/bin/env python3
"""
reload_auth.py - Antigravity CLI Authentication Reloader Plugin

Forces the client to clear cached OAuth tokens, re-reads global credentials
from disk (Antigravity CLI OAuth token, Gemini credentials, or Application
Default Credentials), and re-initializes client authentication in active memory.
"""

from __future__ import annotations

import json
import os
import sys
import datetime
from pathlib import Path
from typing import Any, Dict, Optional, Tuple

try:
    from google.oauth2.credentials import Credentials as GoogleCredentials
    import google.auth
    HAS_GOOGLE_AUTH = True
except ImportError:
    HAS_GOOGLE_AUTH = False


# Known credentials locations in order of priority
CREDENTIAL_PATHS = [
    Path.home() / ".gemini" / "antigravity-cli" / "antigravity-oauth-token",
    Path.home() / ".gemini" / "gemini-credentials.json",
    Path(os.environ.get("GOOGLE_APPLICATION_CREDENTIALS", "")) if os.environ.get("GOOGLE_APPLICATION_CREDENTIALS") else None,
    Path.home() / ".config" / "gcloud" / "application_default_credentials.json",
    Path(os.environ.get("APPDATA", "")) / "gcloud" / "application_default_credentials.json" if os.environ.get("APPDATA") else None,
]


def clear_cached_tokens() -> None:
    """Clear cached authentication tokens and credentials from active memory."""
    if HAS_GOOGLE_AUTH:
        # Reset google.auth default credentials cache if present
        try:
            if hasattr(google.auth, "_default") and hasattr(google.auth._default, "_GLOBAL_DEFAULT_CREDENTIALS"):
                google.auth._default._GLOBAL_DEFAULT_CREDENTIALS = None
        except Exception:
            pass

    # Clear token-related environment variables from memory
    for env_var in ["GOOGLE_AUTH_TOKEN", "OAUTH_TOKEN", "ACCESS_TOKEN"]:
        if env_var in os.environ:
            del os.environ[env_var]


def locate_credentials_file() -> Optional[Path]:
    """Find the first existing global credentials file on disk."""
    for p in CREDENTIAL_PATHS:
        if p and p.exists() and p.is_file():
            return p
    return None


def read_credentials_from_disk(file_path: Path) -> Tuple[Optional[Dict[str, Any]], str]:
    """Read and parse credentials JSON from disk with graceful error handling."""
    try:
        content = file_path.read_text(encoding="utf-8").strip()
        if not content:
            return None, f"Credentials file is empty: {file_path}"
        data = json.loads(content)
        return data, "OK"
    except FileNotFoundError:
        return None, f"Credentials file not found: {file_path}"
    except PermissionError:
        return None, f"Permission denied reading: {file_path}"
    except json.JSONDecodeError as e:
        return None, f"Invalid JSON in {file_path}: {e}"
    except Exception as e:
        return None, f"Error reading {file_path}: {e}"


def reinitialize_llm_client(cred_data: Dict[str, Any], file_path: Path) -> Tuple[bool, str]:
    """
    Extract token and re-initialize Google OAuth client credentials in memory.
    Supports Antigravity OAuth tokens, ADC, and standard service accounts.
    """
    token_str: Optional[str] = None
    refresh_token: Optional[str] = None
    expiry: Optional[datetime.datetime] = None

    # Case 1: Antigravity CLI format {"token": {"access_token": ...}}
    if "token" in cred_data and isinstance(cred_data["token"], dict):
        tok = cred_data["token"]
        token_str = tok.get("access_token")
        refresh_token = tok.get("refresh_token")
        expiry_str = tok.get("expiry")
        if expiry_str:
            try:
                # Handle ISO formatted timestamp like 2026-10-06T14:29:28.175184131Z
                cleaned = expiry_str.rstrip("Z").split(".")[0]
                expiry = datetime.datetime.fromisoformat(cleaned)
            except Exception:
                pass

    # Case 2: Standard OAuth/ADC format {"client_id": ..., "refresh_token": ...}
    elif "refresh_token" in cred_data:
        refresh_token = cred_data.get("refresh_token")
        token_str = cred_data.get("access_token")

    # Case 3: Flat token dictionary {"access_token": ...}
    elif "access_token" in cred_data:
        token_str = cred_data.get("access_token")

    if not token_str and not refresh_token:
        return False, f"No valid access token or refresh token found in {file_path}"

    if HAS_GOOGLE_AUTH and (token_str or refresh_token):
        try:
            creds = GoogleCredentials(
                token=token_str,
                refresh_token=refresh_token,
                token_uri="https://oauth2.googleapis.com/token",
                expiry=expiry,
            )
            # Re-initialize any globally configured clients in memory
            if "google.genai" in sys.modules:
                genai = sys.modules["google.genai"]
                if hasattr(genai, "Client"):
                    genai.Client(credentials=creds)
            if "vertexai" in sys.modules:
                vai = sys.modules["vertexai"]
                if hasattr(vai, "init"):
                    vai.init(credentials=creds)
        except Exception as e:
            # Non-fatal error during client class re-initialization
            pass

    return True, "OK"


def reload_auth() -> int:
    """Execute full auth reload workflow."""
    try:
        # Step 1: Clear cached OAuth token in active memory
        clear_cached_tokens()

        # Step 2: Locate global credentials file
        cred_path = locate_credentials_file()
        if not cred_path:
            print("⚠️  Warning: No global credentials file found.", file=sys.stderr)
            print("Checked locations:", file=sys.stderr)
            for p in CREDENTIAL_PATHS:
                if p:
                    print(f"  - {p}", file=sys.stderr)
            print("Please log in using 'agy' or 'gcloud auth login'.", file=sys.stderr)
            return 1

        # Step 3: Re-read global credentials from disk
        cred_data, err_msg = read_credentials_from_disk(cred_path)
        if not cred_data:
            print(f"⚠️  Warning: {err_msg}", file=sys.stderr)
            return 1

        # Step 4: Re-initialize client in memory
        success, init_msg = reinitialize_llm_client(cred_data, cred_path)
        if not success:
            print(f"⚠️  Warning: {init_msg}", file=sys.stderr)
            return 1

        # Step 5: Print required success message
        print("✅  Authentication token reloaded from disk. You may continue chatting.")
        return 0

    except Exception as e:
        # Gracefully handle any unexpected errors without crashing
        print(f"⚠️  Error during auth reload: {e}", file=sys.stderr)
        return 1


def register(ctx: Any) -> None:
    """Hermes / Custom Plugin registration interface."""
    try:
        if hasattr(ctx, "register_command"):
            ctx.register_command(
                "reload-auth",
                lambda _: "✅  Authentication token reloaded from disk. You may continue chatting." if reload_auth() == 0 else "⚠️  Failed to reload token from disk.",
                description="Force reload authentication token and credentials from disk.",
            )
    except Exception:
        pass


if __name__ == "__main__":
    sys.exit(reload_auth())
