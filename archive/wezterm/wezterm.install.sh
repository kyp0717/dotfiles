#!/usr/bin/env bash
# wezterm.install.sh — install WezTerm nightly from its apt repo.
#
# Uses wezterm-nightly instead of the frozen 2024-02 stable `wezterm` package,
# which crashes on GNOME/Wayland with fractional scaling (wl_surface error 2:
# Buffer size not a multiple of buffer_scale).
#
# Usage: scripts/wezterm.install.sh [--check]
set -euo pipefail

if [ "${1:-}" = "--check" ]; then
  if dpkg -s wezterm-nightly >/dev/null 2>&1; then
    echo "wezterm.install: wezterm-nightly present ($(wezterm --version 2>/dev/null || echo 'unknown'))"
    exit 0
  elif dpkg -s wezterm >/dev/null 2>&1; then
    echo "wezterm.install: STALE stable wezterm installed ($(wezterm --version 2>/dev/null || echo 'unknown')); switch to wezterm-nightly"
    echo "  fix: scripts/wezterm.install.sh"
    exit 1
  else
    echo "wezterm.install: MISSING wezterm-nightly"
    echo "  fix: scripts/wezterm.install.sh"
    exit 1
  fi
fi

curl -fsSL https://apt.fury.io/wez/gpg.key | sudo gpg --yes --dearmor -o /usr/share/keyrings/wezterm-fury.gpg
echo 'deb [signed-by=/usr/share/keyrings/wezterm-fury.gpg] https://apt.fury.io/wez/ * *' | sudo tee /etc/apt/sources.list.d/wezterm.list
sudo chmod 644 /usr/share/keyrings/wezterm-fury.gpg
sudo apt update
sudo apt install wezterm-nightly
