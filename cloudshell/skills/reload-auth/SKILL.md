---
name: reload-auth
description: Force the agent to clear its cached OAuth token, re-read global credentials from disk, and re-initialize client authentication. Use when the user types /reload-auth or rotates accounts.
---

# Reload Authentication Token

When the user types `/reload-auth` or requests an authentication reload:

1. Run the Python reloader script:
   `python3 "$HOME/.gemini/config/plugins/reload-auth/reload_auth.py"`
2. Confirm the success message output to the user:
   "✅  Authentication token reloaded from disk. You may continue chatting."
