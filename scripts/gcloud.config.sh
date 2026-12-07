#!/usr/bin/env bash
# gcloud.config.sh — apply and verify portable non-secret gcloud properties
# from gcloud/properties.conf.
#
# Why not GNU Stow? ~/.config/gcloud holds per-machine credentials
# (credentials.db, access_tokens.db, application_default_credentials.json) and
# `gcloud config set` rewrites configurations/config_default atomically, which
# breaks symlinks. Applying properties via `gcloud config set` keeps portable
# defaults synced across woodlawn and linden while leaving auth/account intact.
#
# --check is strictly read-only: it parses the active configuration INI file
# directly with python3 (without invoking `gcloud`, so it cannot create logs or
# mutate ~/.config/gcloud).
#
# Usage:
#   scripts/gcloud.config.sh          apply portable defaults from gcloud/properties.conf
#   scripts/gcloud.config.sh --check  verify parity, change nothing

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
PROPS_FILE="$REPO/gcloud/properties.conf"
GCLOUD_DIR="${CLOUDSDK_CONFIG:-$HOME/.config/gcloud}"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

if [ ! -f "$PROPS_FILE" ]; then
  echo "gcloud.config: MISSING $PROPS_FILE"
  exit 1
fi

# Parse desired section/property=value entries from gcloud/properties.conf.
mapfile -t PROPS < <(grep -vE '^\s*(#|$)' "$PROPS_FILE" | sed 's/\s*#.*//' | sed 's/^\s*//;s/\s*$//')

if [ "$CHECK_ONLY" -eq 1 ]; then
  fail=0

  if ! command -v gcloud >/dev/null 2>&1; then
    echo "gcloud.config: MISSING gcloud binary (install via scripts/gcloud.install.sh)"
    echo "  fix: scripts/gcloud.install.sh && scripts/gcloud.config.sh"
    exit 1
  fi

  # Determine active configuration name without invoking gcloud.
  active_cfg="default"
  if [ -n "${CLOUDSDK_ACTIVE_CONFIG_NAME:-}" ]; then
    active_cfg="$CLOUDSDK_ACTIVE_CONFIG_NAME"
  elif [ -f "$GCLOUD_DIR/active_config" ]; then
    active_cfg="$(tr -d '[:space:]' < "$GCLOUD_DIR/active_config")"
    [ -n "$active_cfg" ] || active_cfg="default"
  fi
  cfg_ini="$GCLOUD_DIR/configurations/config_${active_cfg}"

  if [ ${#PROPS[@]} -gt 0 ]; then
    if ! python3 - "$cfg_ini" "$PROPS_FILE" <<'PY'
import configparser, pathlib, sys

cfg_ini = pathlib.Path(sys.argv[1])
props_file = pathlib.Path(sys.argv[2])

cp = configparser.ConfigParser()
if cfg_ini.is_file():
    cp.read(cfg_ini)

wanted = []
for raw in props_file.read_text().splitlines():
    line = raw.split("#", 1)[0].strip()
    if not line:
        continue
    key, val = line.split("=", 1)
    section, prop = key.strip().split("/", 1)
    wanted.append((section.strip(), prop.strip(), val.strip()))

drifted = []
for section, prop, want in wanted:
    have = cp.get(section, prop, fallback=None)
    # gcloud stores booleans as True/False; normalize case for boolean comparisons.
    if have is None:
        drifted.append((f"{section}/{prop}", want, "<unset>"))
    elif want.lower() in ("true", "false") and have.lower() == want.lower():
        continue
    elif have != want:
        drifted.append((f"{section}/{prop}", want, have))

if drifted:
    for k, want, have in drifted:
        print(f"gcloud.config: DRIFT {k} (have {have}, want {want})")
    sys.exit(1)

print(f"gcloud.config: OK {len(wanted)} portable propert(y/ies) match ({cfg_ini.name})")
PY
    then
      fail=1
    fi
  else
    echo "gcloud.config: OK no portable properties pinned"
  fi

  if [ -f "$GCLOUD_DIR/credentials.db" ]; then
    echo "gcloud.config: OK per-machine credentials present ($GCLOUD_DIR/credentials.db)"
  else
    echo "gcloud.config: WARN not authenticated on this machine (per-machine: run 'gcloud auth login')"
  fi

  if [ "$fail" -eq 1 ]; then
    echo "  fix: scripts/gcloud.config.sh"
    exit 1
  fi
  exit 0
fi

if ! command -v gcloud >/dev/null 2>&1; then
  echo "gcloud.config: gcloud is not installed yet; run scripts/gcloud.install.sh first." >&2
  exit 1
fi

applied=0
for entry in "${PROPS[@]}"; do
  [ -n "$entry" ] || continue
  key="${entry%%=*}"
  val="${entry#*=}"
  key="${key//[[:space:]]/}"
  val="${val#"${val%%[![:space:]]*}"}"
  val="${val%"${val##*[![:space:]]}"}"
  gcloud config set --quiet "$key" "$val"
  applied=$((applied + 1))
done

echo "gcloud.config: applied $applied portable propert(y/ies) from gcloud/properties.conf"
if [ ! -f "$GCLOUD_DIR/credentials.db" ]; then
  echo "gcloud.config: per-machine auth not yet configured; run:"
  echo "  gcloud auth login"
  echo "  gcloud auth application-default login   # optional, for local SDK/app code"
fi
