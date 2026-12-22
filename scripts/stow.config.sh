#!/usr/bin/env bash
# stow.config.sh — deploy and verify GNU Stow symlink packages.
#
# Actively stowed packages:
#   - Standard:    nushell, nvim, starship, wezterm, pi
#   - No-folding:  gemini, tern (keeps runtime state out of the repo)
#
# Intentionally excluded:
#   - shell/:  ~/.profile holds per-machine secrets (e.g. BRAVE_API_KEY)
#   - zed/:    managed via scripts/settings.config.sh (JSON merge, not symlink)
#   - gcloud/: managed via scripts/gcloud.config.sh (~/.config/gcloud holds auth DBs)
#
# Usage:
#   scripts/stow.config.sh          deploy/refresh all stowed symlinks
#   scripts/stow.config.sh --check  verify links & detect drift, change nothing

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
REPO_REAL="$(readlink -f "$REPO")"

STANDARD_PKGS=(nushell nvim starship wezterm pi)
NOFOLD_PKGS=(gemini tern)

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

if ! command -v stow >/dev/null 2>&1; then
  echo "stow.config: MISSING stow (install via scripts/ubuntu.install.sh)"
  exit 1
fi

check_pkg_files() {
  local pkg="$1"
  local pkg_fail=0
  local count=0

  # Walk live non-ignored files in this package (handles both committed and newly added files,
  # and skips unstaged deletions and gitignored files like history.txt / node_modules).
  while IFS= read -r git_path; do
    [ -n "$git_path" ] || continue
    [ -f "$REPO/$git_path" ] || continue
    local rel="${git_path#"$pkg"/}"
    case "$rel" in
      .stow-local-ignore|settings.base.json|README|README.*) continue ;;
    esac
    count=$((count + 1))
    local target="$HOME/$rel"
    local expected="$REPO_REAL/$git_path"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
      echo "stow.config: MISSING ~/$rel ($pkg)"
      pkg_fail=1
    else
      local resolved
      resolved="$(readlink -f "$target" 2>/dev/null || true)"
      if [ "$resolved" != "$expected" ]; then
        echo "stow.config: DRIFT ~/$rel ($pkg; resolves to ${resolved:-broken}, expected repo)"
        pkg_fail=1
      fi
    fi
  done < <(git -C "$REPO" ls-files --cached --others --exclude-standard "$pkg")

  if [ "$pkg_fail" -eq 0 ]; then
    echo "stow.config: OK $pkg ($count file(s) linked)"
  fi
  return "$pkg_fail"
}

check_dangling_repo_links() {
  local d_fail=0
  local dir
  for dir in "$HOME/.pi/agent" "$HOME/.pi/providers" "$HOME/.gemini/antigravity-cli"; do
    [ -d "$dir" ] || continue
    while IFS= read -r link; do
      [ -n "$link" ] || continue
      local raw_target
      raw_target="$(readlink "$link" 2>/dev/null || true)"
      case "$raw_target" in
        *dotfiles*)
          echo "stow.config: DANGLING symlink $link -> $raw_target (remove with: rm '$link')"
          d_fail=1
          ;;
      esac
    done < <(find "$dir" -maxdepth 2 -type l ! -exec test -e {} \; -print 2>/dev/null)
  done
  return "$d_fail"
}

# Remove legacy absolute symlinks that already point into $REPO_REAL/$pkg so
# GNU Stow can replace them with stow-owned relative symlinks. Never touches
# real files or symlinks pointing outside the repo.
normalize_abs_repo_symlinks() {
  local pkg="$1"
  local pkg_real="$REPO_REAL/$pkg"
  local candidate
  while IFS= read -r git_path; do
    [ -n "$git_path" ] || continue
    [ -f "$REPO/$git_path" ] || continue
    local rel="${git_path#"$pkg"/}"
    case "$rel" in
      .stow-local-ignore|settings.base.json|README|README.*) continue ;;
    esac
    # Check both the file path and its immediate .config/<app> parent (folded dir).
    for candidate in "$HOME/$rel" "$HOME/$(dirname "$rel")"; do
      [ -L "$candidate" ] || continue
      local raw resolved
      raw="$(readlink "$candidate" 2>/dev/null || true)"
      case "$raw" in
        /*)
          resolved="$(readlink -f "$candidate" 2>/dev/null || true)"
          case "$resolved" in
            "$pkg_real"|"$pkg_real"/*)
              rm "$candidate"
              ;;
          esac
          ;;
      esac
    done
  done < <(git -C "$REPO" ls-files --cached --others --exclude-standard "$pkg")
}

if [ "$CHECK_ONLY" -eq 1 ]; then
  fail=0
  for pkg in "${STANDARD_PKGS[@]}"; do
    check_pkg_files "$pkg" || fail=1
    if ! (cd "$REPO" && stow -n "$pkg" >/dev/null 2>&1); then
      echo "stow.config: CONFLICT stow -n $pkg failed (legacy absolute symlink or drifted file)"
      fail=1
    fi
  done
  for pkg in "${NOFOLD_PKGS[@]}"; do
    check_pkg_files "$pkg" || fail=1
    if [ -d "$HOME/.gemini/antigravity-cli" ]; then
      if ! (cd "$REPO" && stow -n --no-folding "$pkg" >/dev/null 2>&1); then
        echo "stow.config: CONFLICT stow -n --no-folding $pkg failed"
        fail=1
      fi
    fi
  done
  check_dangling_repo_links || fail=1

  if [ "$fail" -eq 1 ]; then
    echo "  fix: scripts/stow.config.sh"
    exit 1
  fi
  exit 0
fi

cd "$REPO"
for pkg in "${STANDARD_PKGS[@]}"; do
  normalize_abs_repo_symlinks "$pkg"
done
stow "${STANDARD_PKGS[@]}"
mkdir -p "$HOME/.gemini/antigravity-cli"
stow --no-folding "${NOFOLD_PKGS[@]}"
echo "stow.config: deployed (${STANDARD_PKGS[*]} ${NOFOLD_PKGS[*]})"
