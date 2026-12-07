#!/usr/bin/env bash
# settings.config.sh — reconcile portable JSON baselines into app-mutated
# settings files (~/.gemini/antigravity-cli/settings.json,
# ~/.pi/agent/settings.json, ~/.config/zed/settings.json).
#
# Unlike stow symlinks, these files are rewritten by the apps themselves with
# machine-local state (trustedWorkspaces, changelog versions, local packages).
# Merging portable baselines preserves local keys and prevents symlink breaks
# and git diff churn.
#
# Usage:
#   scripts/settings.config.sh            merge baselines into live files
#   scripts/settings.config.sh --check    verify parity, change nothing
#   scripts/settings.config.sh --dry-run  preview planned changes

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"

if ! command -v node >/dev/null 2>&1; then
  echo "settings.config: MISSING node (required for JSON baseline merge)"
  exit 1
fi

exec node "$HERE/lib/json-merge.mjs" \
  --manifest "$HERE/settings.manifest.json" \
  --repo "$REPO" \
  "$@"
