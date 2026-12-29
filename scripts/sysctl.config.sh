#!/usr/bin/env bash
# sysctl.config.sh — install sysctl drop-ins from this repo into /etc/sysctl.d.
#
# Currently: 90-dual-nic-arp.conf — sets arp_ignore=1 and arp_announce=2 so
# wired Ethernet and Wi-Fi on the same LAN subnet do not trigger NetworkManager
# DHCP ACD IP-conflict detection and drop the wired IPv4 default route.
#
# Idempotent: skips when every installed drop-in already matches the repo copy.
# Portable across woodlawn and linden (uses all/default interface scopes, no
# hardcoded NIC names).
#
# Usage:
#   scripts/sysctl.config.sh          install/update drop-ins and reload (needs sudo)
#   scripts/sysctl.config.sh --check  report drift, change nothing

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SYSCTL_SRC_DIR="$REPO_ROOT/resource/remote-boot"
SYSCTL_DST_DIR="/etc/sysctl.d"

stale=()
for src in "$SYSCTL_SRC_DIR"/*.conf; do
  [ -f "$src" ] || continue
  name="$(basename "$src")"
  dst="$SYSCTL_DST_DIR/$name"
  if [ ! -f "$dst" ] || ! cmp -s "$src" "$dst"; then
    stale+=("$name")
  fi
done

if [ "${1:-}" = "--check" ]; then
  if [ ${#stale[@]} -eq 0 ]; then
    echo "sysctl.config: all drop-ins installed and current"
  else
    echo "sysctl.config: MISSING or STALE: ${stale[*]}"
    echo "  fix: scripts/sysctl.config.sh"
    exit 1
  fi
  exit 0
fi

if [ ${#stale[@]} -eq 0 ]; then
  echo "sysctl.config: nothing to do, drop-ins already current"
  exit 0
fi

for name in "${stale[@]}"; do
  echo "sysctl.config: installing $name"
  sudo install -m 0644 "$SYSCTL_SRC_DIR/$name" "$SYSCTL_DST_DIR/$name"
done
sudo sysctl --system >/dev/null
echo "sysctl.config: done"
