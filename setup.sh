#!/usr/bin/env bash
# ==============================================================================
# Google Cloud Shell Vault - Root Runner Forwarder
# Executes the Cloud Shell setup engine located in cloudshell/setup.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/cloudshell/setup.sh" "$@"
