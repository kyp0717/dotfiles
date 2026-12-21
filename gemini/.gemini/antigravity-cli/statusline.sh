#!/usr/bin/env bash
command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
dir=$(printf '%s' "$input" | jq -r '.workspace.project_dir // .cwd // ""')
project=${dir:+$(basename -- "$dir")}
branch=""
if [ -n "$dir" ] && [ -d "$dir" ]; then
  branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)
fi
model=$(printf '%s' "$input" | jq -r '.model.display_name // ""')

gix_session=""
gix_role=""
gix_domains=""
gix_mode=""
if [ -n "$dir" ] && { [ -d "$dir/.gix" ] || [ -d "$dir/.agents" ]; }; then
  agent_pid=$PPID
  if [ -n "$agent_pid" ]; then
    pcomm=$(ps -o comm= -p "$agent_pid" 2>/dev/null | tr -d '[:space:]')
    case "$pcomm" in
      sh|bash|zsh|dash|fish)
        gppid=$(ps -o ppid= -p "$agent_pid" 2>/dev/null | tr -d '[:space:]')
        [ -n "$gppid" ] && [ "$gppid" != "0" ] && agent_pid=$gppid
        ;;
    esac
  fi

  if [ -n "${GIX_SESSION_ID:-}" ]; then
    gix_session=$GIX_SESSION_ID
    manifest="$dir/.agents/sessions/$gix_session.json"
    if [ -f "$manifest" ]; then
      gix_role=$(jq -r '.role // ""' "$manifest" 2>/dev/null)
      gix_domains=$(jq -r '(.domains // []) | join(",")' "$manifest" 2>/dev/null)
    fi
  elif [ -d "$dir/.agents/sessions" ] && [ -n "$agent_pid" ]; then
    for mf in "$dir/.agents/sessions"/*.json; do
      [ -f "$mf" ] || continue
      if jq -e --argjson pid "$agent_pid" '.pid == $pid' "$mf" >/dev/null 2>&1; then
        gix_session=$(jq -r '.id // ""' "$mf" 2>/dev/null)
        gix_role=$(jq -r '.role // ""' "$mf" 2>/dev/null)
        gix_domains=$(jq -r '(.domains // []) | join(",")' "$mf" 2>/dev/null)
        break
      fi
    done
  fi

  if [ -z "$gix_role" ] && [ -n "${GIX_ROLE:-}" ]; then
    gix_role=$GIX_ROLE
  fi
  if [ -z "$gix_role" ] && [ -f "$dir/.gix/domains.lock.json" ]; then
    gix_role=$(jq -r '.project_meta.default_role // ""' "$dir/.gix/domains.lock.json" 2>/dev/null)
  fi
  if [ -z "$gix_role" ] && [ -d "$dir/.gix" ]; then
    gix_role="gix"
  fi

  if [ -z "$gix_session" ] && [ -n "$agent_pid" ]; then
    gix_session="pid-$agent_pid"
  fi

  if [ -n "$model" ] && [ -n "$agent_pid" ]; then
    sess_dir="$dir/.agents/sessions"
    model_file="$sess_dir/.model-$agent_pid"
    if [ ! -f "$model_file" ] || [ "$(cat "$model_file" 2>/dev/null)" != "$model" ]; then
      mkdir -p "$sess_dir" 2>/dev/null && printf '%s\n' "$model" > "$model_file.tmp.$$" 2>/dev/null && mv -f "$model_file.tmp.$$" "$model_file" 2>/dev/null || true
    fi
  fi

  gix_bin=$(command -v gix 2>/dev/null || true)
  if [ -z "$gix_bin" ] && [ -x "$HOME/.local/bin/gix" ]; then
    gix_bin="$HOME/.local/bin/gix"
  fi
  if [ -n "$gix_bin" ]; then
    gix_mode=$("$gix_bin" mode status --dir "$dir" --short 2>/dev/null || true)
  fi
  if [ -z "$gix_mode" ] && [ -f "$dir/.agents/mode-state.json" ]; then
    mk=$(jq -r '.mode_kind // ""' "$dir/.agents/mode-state.json" 2>/dev/null)
    ms=$(jq -r '.mode // ""' "$dir/.agents/mode-state.json" 2>/dev/null)
    if [ -n "$mk" ]; then
      if [ -n "$ms" ] && [ "$ms" != "$mk" ]; then
        gix_mode="$mk ($ms)"
      else
        gix_mode="$mk"
      fi
    fi
  fi
  if [ -z "$gix_mode" ]; then
    gix_mode="${GIX_MODE_KIND:-pipeline}"
  fi
fi

printf '\033[1;36m%s\033[0m' "$project"
[ -n "$branch" ] && printf ' \033[33m(%s)\033[0m' "$branch"
if [ -n "$gix_session" ]; then
  printf ' | \033[35mgix:%s\033[0m' "$gix_session"
  [ -n "$gix_role" ] && printf ' \033[32mrole:%s\033[0m' "$gix_role"
  if [ -n "$gix_mode" ]; then
    case "$gix_mode" in
      studio*) printf ' \033[1;33mmode:%s\033[0m' "$gix_mode" ;;
      *)       printf ' \033[36mmode:%s\033[0m' "$gix_mode" ;;
    esac
  fi
  [ -n "$gix_domains" ] && printf ' \033[2m[%s]\033[0m' "$gix_domains"
fi
printf '\n'
