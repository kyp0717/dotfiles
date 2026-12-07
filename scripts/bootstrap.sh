#!/usr/bin/env bash
# bootstrap.sh — make this machine match the repo.
#
# Composes the *.install.sh (software) and *.config.sh (settings, stow
# symlinks, merged JSON baselines, dsh harness, whisper status) scripts.
# Every step is idempotent; re-running on a drifted machine repairs it.
#
# HARD RULE: every composed script must support --check and --check must
# never install or mutate anything. A neovim.install.sh without --check once
# ran a full install during a check pass; its cleanup trap deleted the repo.
#
# Usage:
#   scripts/bootstrap.sh           full setup
#   scripts/bootstrap.sh --check   full parity report only, change nothing

set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

STEPS=(
  path.config.sh
  ubuntu.install.sh
  udev.config.sh
  stow.config.sh
  settings.config.sh
  pi.install.sh
  node.install.sh
  tla.install.sh
  nerdfonts.install.sh
  neovim.install.sh
  starship.install.sh
  wezterm.install.sh
  gcloud.install.sh
  gcloud.config.sh
  dsh.config.sh
  whisper.config.sh
)

if [ "${1:-}" = "--check" ]; then
  fail=0
  for step in "${STEPS[@]}"; do
    [ -f "$HERE/$step" ] || continue
    grep -q -- '--check' "$HERE/$step" || { echo "bootstrap: $step has no --check mode, skipping (unsafe)"; fail=1; continue; }
    "$HERE/$step" --check || fail=1
  done
  exit "$fail"
fi

for step in "${STEPS[@]}"; do
  [ -f "$HERE/$step" ] && { echo "== $step"; "$HERE/$step"; }
done

echo "bootstrap: done"
