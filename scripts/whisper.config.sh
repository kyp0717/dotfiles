#!/usr/bin/env bash
# whisper.config.sh — verify local rust-whisper-server STT parity (model file,
# systemd user unit path alignment, service health, and pi-voice-stt config).
#
# Per AGENTS.md, the Rust binary, ggml-base.bin model (147 MB), and systemd
# unit are per-machine state. This script is read-only: --check exits non-zero
# on drift; running without --check prints status and points to SETUP.md.
#
# Usage:
#   scripts/whisper.config.sh --check   verify parity, change nothing
#   scripts/whisper.config.sh           print status (no mutation)

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
REPO_REAL="$(readlink -f "$REPO")"
WHISPER_DIR="$REPO_REAL/resource/microphone/rust-whisper-server"
MODEL_FILE="$WHISPER_DIR/ggml-base.bin"
UNIT_FILE="$HOME/.config/systemd/user/rust-whisper-server.service"
STT_JSON="$HOME/.pi/agent/stt.json"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

fail=0

if [ -s "$MODEL_FILE" ]; then
  echo "whisper.config: OK model present (ggml-base.bin)"
else
  echo "whisper.config: MISSING model $MODEL_FILE"
  fail=1
fi

if [ ! -f "$UNIT_FILE" ]; then
  echo "whisper.config: MISSING systemd unit $UNIT_FILE"
  fail=1
elif ! grep -q "WorkingDirectory=$WHISPER_DIR" "$UNIT_FILE" \
  || ! grep -q "ExecStart=$WHISPER_DIR/run.sh" "$UNIT_FILE"; then
  echo "whisper.config: DRIFT systemd unit paths do not match $WHISPER_DIR"
  fail=1
else
  echo "whisper.config: OK systemd unit paths match repo"
fi

if command -v systemctl >/dev/null 2>&1; then
  if systemctl --user is-active --quiet rust-whisper-server 2>/dev/null; then
    echo "whisper.config: OK rust-whisper-server service active"
  else
    echo "whisper.config: DOWN rust-whisper-server service is not active"
    fail=1
  fi
else
  echo "whisper.config: WARN systemctl not found; skipping service check"
fi

if command -v curl >/dev/null 2>&1; then
  health="$(curl -fsS -m 2 http://localhost:10301/health 2>/dev/null || true)"
  if [ "$health" = "OK" ]; then
    echo "whisper.config: OK http://localhost:10301/health -> OK"
  else
    echo "whisper.config: FAIL http://localhost:10301/health (${health:-unreachable})"
    fail=1
  fi
fi

if [ -f "$STT_JSON" ] && grep -q '"local"' "$STT_JSON"; then
  echo "whisper.config: OK ~/.pi/agent/stt.json (local provider)"
else
  echo "whisper.config: MISSING or DRIFT $STT_JSON (expected local provider)"
  fail=1
fi

if [ "$fail" -eq 1 ]; then
  echo "  fix: see resource/microphone/rust-whisper-server/SETUP.md"
  if [ "$CHECK_ONLY" -eq 1 ]; then
    exit 1
  fi
fi
exit 0
