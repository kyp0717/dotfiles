#!/usr/bin/env bash
# gcloud.install.sh — install Google Cloud CLI packages from Google's official
# signed APT repository.
#
# The package list lives in gcloud.requirements.txt (next to this script).
# To add an optional component (e.g. google-cloud-cli-gke-gcloud-auth-plugin),
# add a line there — do not edit this script.
#
# Installs system-wide in /usr/bin so both bash and nushell pick it up
# automatically, and updates flow through regular `apt upgrade`.
#
# Idempotent: skips install when all required packages, the keyring, and the
# APT source file are already present.
#
# Usage:
#   scripts/gcloud.install.sh          install Google Cloud CLI (needs sudo)
#   scripts/gcloud.install.sh --check  report status, change nothing

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIST="$HERE/gcloud.requirements.txt"
KEYRING="/usr/share/keyrings/cloud.google.gpg"
SOURCE_LIST="/etc/apt/sources.list.d/google-cloud-sdk.list"
SOURCE_LINE="deb [signed-by=${KEYRING}] https://packages.cloud.google.com/apt cloud-sdk main"

mapfile -t PACKAGES < <(grep -vE '^\s*(#|$)' "$LIST" | sed 's/\s*#.*//' | awk '{print $1}')

missing=()
for pkg in "${PACKAGES[@]}"; do
  dpkg -s "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
done

repo_configured=1
[ -f "$KEYRING" ] && [ -f "$SOURCE_LIST" ] || repo_configured=0

if [ "${1:-}" = "--check" ]; then
  if [ ${#missing[@]} -eq 0 ] && [ "$repo_configured" -eq 1 ]; then
    ver="$(dpkg-query -W -f='${Version}' google-cloud-cli 2>/dev/null || echo 'unknown')"
    echo "gcloud.install: all ${#PACKAGES[@]} required package(s) installed (google-cloud-cli $ver)"
    exit 0
  fi
  if [ ${#missing[@]} -gt 0 ]; then
    echo "gcloud.install: MISSING: ${missing[*]}"
  fi
  if [ "$repo_configured" -eq 0 ]; then
    echo "gcloud.install: MISSING Google Cloud APT keyring or source list"
  fi
  echo "  fix: scripts/gcloud.install.sh"
  exit 1
fi

if [ ${#missing[@]} -eq 0 ] && [ "$repo_configured" -eq 1 ]; then
  ver="$(dpkg-query -W -f='${Version}' google-cloud-cli 2>/dev/null || echo 'unknown')"
  echo "gcloud.install: nothing to do, all ${#PACKAGES[@]} package(s) installed (google-cloud-cli $ver)"
  exit 0
fi

if ! sudo -n true 2>/dev/null && ! sudo -v; then
  echo "gcloud.install: sudo is required to configure the APT repo and install Google Cloud CLI." >&2
  exit 1
fi

missing_prereqs=()
for pkg in ca-certificates gnupg curl; do
  dpkg -s "$pkg" >/dev/null 2>&1 || missing_prereqs+=("$pkg")
done
if [ ${#missing_prereqs[@]} -gt 0 ]; then
  echo "gcloud.install: installing prerequisites: ${missing_prereqs[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing_prereqs[@]}"
fi

if [ "$repo_configured" -eq 0 ]; then
  echo "gcloud.install: configuring Google Cloud APT repository..."
  curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
    | sudo gpg --yes --dearmor -o "$KEYRING"
  sudo chmod 644 "$KEYRING"
  printf '%s\n' "$SOURCE_LINE" | sudo tee "$SOURCE_LIST" >/dev/null
fi

if [ ${#missing[@]} -gt 0 ]; then
  echo "gcloud.install: installing: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
fi

echo ""
echo "gcloud.install: installed $(gcloud version 2>/dev/null | head -1 || echo 'google-cloud-cli')"
echo "Next steps:"
echo "  scripts/gcloud.config.sh    # apply portable non-secret defaults"
echo "  gcloud auth login           # per-machine OAuth login (never tracked in git)"
