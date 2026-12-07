# Handoff: dotfiles hardening (JSON-merge settings + full parity checks)

Date: 2026-12-06. Machine: `linden`.

## What changed

1. **App-mutated JSON settings moved from stow symlinks to declarative baseline merge** (`scripts/settings.config.sh`, `scripts/settings.manifest.json`, `scripts/lib/json-merge.mjs` + unit tests in `scripts/lib/json-merge.test.mjs`):
   - `gemini/settings.base.json` → `~/.gemini/antigravity-cli/settings.json` (`unionArrays: ["permissions.allow"]`, enforces `0600`, preserves machine-local `trustedWorkspaces`).
   - `pi/settings.base.json` → `~/.pi/agent/settings.json` (enforces portable theme/provider/model prefs; preserves `packages`, `lastChangelogVersion`, `extensionChangelogVersions`).
   - `zed/settings.base.json` → `~/.config/zed/settings.json` (JSONC-safe parser; preserves machine-local keys).
   - Added `.stow-local-ignore` in `gemini/`, `pi/`, and `zed/` so GNU Stow ignores `settings.base.json`, and removed the old stowed `settings.json` files.
2. **Full parity coverage in `scripts/bootstrap.sh --check`:**
   - Added `scripts/stow.config.sh` (verifies all stowed package files resolve inside `~/dotfiles`, runs `stow -n`, detects dangling repo symlinks, and safely normalizes legacy absolute repo symlinks on apply).
   - Added `scripts/dsh.config.sh` (verifies `settings.yaml`, `cordis.patch.yml`, `kimi` preset, and all `dsh/skills/*` entries).
   - Added `scripts/whisper.config.sh` (verifies `ggml-base.bin`, systemd unit paths, active service, `localhost:10301/health`, and `~/.pi/agent/stt.json`).
   - Wired `stow.config.sh`, `settings.config.sh`, `dsh.config.sh`, and `whisper.config.sh` directly into `scripts/bootstrap.sh` (both apply and `--check`).

## Live state on `linden`

- Removed dangling `~/.pi/agent/models.json` symlink left over from `b985dd8`.
- Applied `scripts/settings.config.sh` and `scripts/stow.config.sh` (normalized Sep 10 absolute symlinks for `nushell`, `starship`, `wezterm` into stow-owned relative symlinks).
- Verified `scripts/stow.config.sh --check`, `scripts/settings.config.sh --check`, `scripts/whisper.config.sh --check`, and `node --test scripts/lib/json-merge.test.mjs` all pass.
- Remaining pre-existing drift on `linden` flagged by `scripts/bootstrap.sh --check` (not touched here): `udev.config`, `pi.install` harness, `node.install` upgrades, `nerdfonts.install`, and 1 missing dsh skill (`lesson-learned`).

## Next machine (`woodlawn`)

On `woodlawn`, after `git pull`:

```bash
cd ~/dotfiles
scripts/settings.config.sh   # converts old settings.json symlinks into merged regular files
scripts/pi.install.sh        # re-registers pinned packages in ~/.pi/agent/settings.json if the old symlink went dangling on git pull
scripts/stow.config.sh       # refreshes stow links cleanly
scripts/bootstrap.sh --check # verify full parity
```

If `woodlawn` had any custom `trustedWorkspaces` in `~/.gemini/antigravity-cli/settings.json` while it was a symlink before `git pull`, copy the live file to a backup before `git pull` (or note that `agy`'s atomic writes likely already detached it into a regular file, in which case `scripts/settings.config.sh` preserves it automatically).
