#!/usr/bin/env bash
# ==============================================================================
# 🔍 Google Cloud Shell Identity & Connection Probe
# Run this inside any Google Cloud Shell terminal to extract connection metadata.
# ==============================================================================

ALIAS_NAME="${1:-work}"
ACCOUNT_EMAIL="$(gcloud config get-value account 2>/dev/null || echo '')"
PROJECT_ID="$(gcloud config get-value project 2>/dev/null || echo '')"
LINUX_USER="$(whoami 2>/dev/null || echo "$USER")"
HOST_NAME="$(hostname 2>/dev/null || echo 'cloudshell')"

echo "=================================================================="
echo "=== CLOUD SHELL DETAILS ==="
echo "Email Account: $ACCOUNT_EMAIL"
echo "Project ID:    $PROJECT_ID"
echo "Linux User:    $LINUX_USER"
echo "Hostname:      $HOST_NAME"
echo "==========================="
echo "=================================================================="
echo ""
echo "📋 HOW TO LINK THIS INSTANCE TO YOUR LOCAL WINDOWS PC:"
echo ""
echo "Option A (PowerShell Command):"
echo "  Run this single command in PowerShell on your local PC:"
if [ -n "$ACCOUNT_EMAIL" ]; then
    echo "  Add-CloudShellAlias -Alias \"$ALIAS_NAME\" -Email \"$ACCOUNT_EMAIL\""
else
    echo "  Add-CloudShellAlias -Alias \"$ALIAS_NAME\" -Email \"your_email@example.com\""
fi
echo ""
echo "Option B (Paste Full Probe Output):"
echo "  Copy this entire block and pass it into Add-CloudShellAlias in PowerShell."
echo ""
echo "🚀 AFTER LINKING, CONNECT ANYTIME VIA:"
echo "  cssh$ALIAS_NAME   (or: cssh $ALIAS_NAME)"
echo "=================================================================="
