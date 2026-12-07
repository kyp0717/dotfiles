#!/usr/bin/env bash
# dsh.config.sh — deploy and verify DeepSeek Harness (dsh) configuration and
# vendored skills (settings.yaml, cordis.patch.yml, kimi preset, ~/.dsh/skills).
#
# Usage:
#   scripts/dsh.config.sh          run dsh:setup and skills:install
#   scripts/dsh.config.sh --check  verify parity, change nothing

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
DSH_HOME="$HOME/.dsh"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

if [ "$CHECK_ONLY" -eq 1 ]; then
  fail=0

  settings="$DSH_HOME/settings.yaml"
  if [ ! -f "$settings" ]; then
    echo "dsh.config: MISSING $settings"
    fail=1
  elif ! grep -q "kimi-coding" "$settings" || ! grep -q "nvidia:" "$settings"; then
    echo "dsh.config: DRIFT $settings (missing kimi-coding or nvidia profile)"
    fail=1
  else
    echo "dsh.config: OK settings.yaml (kimi-coding + nvidia present)"
  fi

  patch_file="$DSH_HOME/profiles/web/cordis.patch.yml"
  if [ ! -f "$patch_file" ] || ! grep -q "subagent-kimi" "$patch_file"; then
    echo "dsh.config: MISSING or DRIFT $patch_file (subagent-kimi not configured)"
    fail=1
  else
    echo "dsh.config: OK cordis.patch.yml (subagent-kimi present)"
  fi

  preset_file="$DSH_HOME/.agent-presets/kimi/agent.cordis.yml"
  if [ ! -f "$preset_file" ] || ! grep -q "tool-subagent-kimi" "$preset_file"; then
    echo "dsh.config: MISSING or DRIFT $preset_file (kimi preset not configured)"
    fail=1
  else
    echo "dsh.config: OK kimi agent preset"
  fi

  missing_skills=()
  total_skills=0
  if [ -d "$REPO/dsh/skills" ]; then
    for skill_dir in "$REPO/dsh/skills"/*/; do
      [ -d "$skill_dir" ] || continue
      name="$(basename "$skill_dir")"
      total_skills=$((total_skills + 1))
      if [ ! -d "$DSH_HOME/skills/$name" ]; then
        missing_skills+=("$name")
      fi
    done
  fi
  if [ ${#missing_skills[@]} -gt 0 ]; then
    echo "dsh.config: MISSING ${#missing_skills[@]}/$total_skills dsh skill(s): ${missing_skills[*]}"
    fail=1
  else
    echo "dsh.config: OK dsh skills ($total_skills/$total_skills repo skills installed)"
  fi

  if [ "$fail" -eq 1 ]; then
    echo "  fix: scripts/dsh.config.sh"
    exit 1
  fi
  exit 0
fi

cd "$REPO"
npm run dsh:setup
npm run skills:install
echo "dsh.config: deployed"
