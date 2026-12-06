# 2026-12-06 — WezTerm switched to wezterm-nightly (Wayland scaling crash fix)

## Done on linden

- Diagnosed intermittent post-boot WezTerm startup failures: GNOME/Mutter killed `wezterm` (`20240203-110809-5046fc22`) with `wl_surface: error 2: Buffer size (12x705) must be an integer multiple of the buffer_scale (2)` (or `Broken pipe (os error 32)`) due to a Wayland CSD border race under 150% fractional scaling.
- Updated `scripts/wezterm.install.sh` to install and `--check` `wezterm-nightly` from the existing `apt.fury.io/wez` repo (the `wezterm` stable package has not updated since Feb 2024).
- Installed `wezterm-nightly` (`20261204-074707-a8bf87e5`) on `linden` and confirmed `scripts/wezterm.install.sh --check` passes.
- Fixed a `wezterm-nightly` Wayland `gui-startup` Lua error in `wezterm/.config/wezterm/wezterm.lua` (`wezterm.gui.screens().active` threw `no screens were found`); replaced with `window:gui_window():maximize()`.
- Verified 3/3 fresh `wezterm start --always-new-process` launches exit cleanly with zero errors.
- Captured lesson in `resource/lessons/edge.20261206.wezterm-stable-wayland-scale-crash.md`.

## For woodlawn at next rotation

1. `git pull` in `~/dotfiles` (updates `wezterm.lua` via the existing stow symlink).
2. Run `scripts/wezterm.install.sh` to replace the frozen 2024 `wezterm` package with `wezterm-nightly` (`scripts/bootstrap.sh --check` will flag `STALE stable wezterm` until this is done).
3. Smoke-test with `wezterm start --always-new-process -- /bin/sh -c 'sleep 0.5'` and verify zero errors.
