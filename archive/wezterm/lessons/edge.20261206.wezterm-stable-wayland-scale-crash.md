# WezTerm stable (2024-02) races and crashes on GNOME/Wayland with fractional scaling

**Date and source:** 2026-12-06, diagnosed on `linden` from `journalctl --user` after repeated WezTerm startup failures right after boot (`wl_surface#71: error 2: Buffer size (12x705) must be an integer multiple of the buffer_scale (2)`).

## What happened

Across multiple boots on `linden` (Ubuntu 26.04, GNOME Shell / Mutter 50.1, Wayland, 4K display at 150% fractional scaling), the first several attempts to launch WezTerm died silently ~600 ms after start, while retrying a few seconds to a couple minutes later succeeded:

- Dec 06 09:26:13, 09:26:15, 09:26:18 — all killed within ~630 ms (`wl_surface#71` / `#40: error 2: Buffer size (12x705) must be an integer multiple of the buffer_scale (2)`), followed by a clean launch at 09:28:40.
- Dec 06 00:00:00, 00:00:34, 00:00:40, 00:00:59 — alternating `Buffer size (12x705)` (`os error 71`) and `Error while flushing display: Broken pipe (os error 32)`, followed by a clean launch at 00:04:10.
- Nov 30 13:45:16 (`Buffer size (2517x12)`), Dec 01 07:39:52–07:40:01, Dec 02 08:37:04 — same compositor kill, succeeding on retry 4–19 s later.

`apt-cache policy wezterm` showed the stable `wezterm` package in `https://apt.fury.io/wez` is still frozen at `20240203-110809-5046fc22`. The earlier lesson (`edge.20261026.wezterm-config-reload-kills-window.md`) assumed `apt install wezterm` would upgrade past the 2024 build, but upstream never cut a newer stable package—all Wayland fixes ship in `wezterm-nightly` from the same apt repo (`20261204-074707-a8bf87e5`).

## Why it happened

1. `~/.config/monitors.xml` sets `<scale>1.5</scale>` on the 3840x2160 HDMI-1 monitor. On Wayland with fractional scaling, Mutter assigns an integer `buffer_scale = 2` (`ceil(1.5)`) to surfaces without fractional viewports, and strictly disconnects any client that attaches a buffer with an odd width or height (`wl_surface` error 2).
2. WezTerm `20240203` draws five `wl_subsurface` client-side decoration (CSD) resize-border strips (`12` px = `6 * scale 2`) when `window_decorations` includes `RESIZE`. At startup—before the `gui-startup` hook in `wezterm/.config/wezterm/wezterm.lua` resizes the window to `active.width × active.height` (even dimensions)—the initial window height (`705` px) is odd.
3. Whether a launch survives is a startup timing race between committing the initial `12x705` CSD border, Mutter delivering `wl_output.scale(2)` / `xdg_surface.configure`, and `gui-startup` applying the full-screen resize. Cold-cache launches early in a session lose the race more often, making it look like a boot-delay issue when it is actually a Wayland protocol race (upstream `#5340`, `#5263`, `#7862`).

## The fix

- Updated `scripts/wezterm.install.sh` to install `wezterm-nightly` (which declares `Conflicts: wezterm` and replaces it cleanly in place) and updated `--check` to verify `dpkg -s wezterm-nightly` rather than just `command -v wezterm`, so `bootstrap.sh --check` flags any machine still on the frozen 2024 `wezterm` package.
- Verified `wezterm.prerm` / `wezterm.postinst` only touch `update-alternatives` and do not kill running `wezterm-gui` processes, so upgrading from inside a live WezTerm session is safe.
- Smoke-testing `wezterm-nightly` (`20261204-074707-a8bf87e5`) immediately caught a second compatibility issue in `wezterm/.config/wezterm/wezterm.lua`: the old `gui-startup` workaround calling `wezterm.gui.screens().active` threw `ERROR wezterm_gui > while processing gui-startup event: no screens were found` on Wayland (upstream `#6936`). Replaced it with `window:gui_window():maximize()`; 3/3 fresh `--always-new-process` launches then exited cleanly with zero errors.

## Rules that fall out

- **Track `wezterm-nightly`, not `wezterm`, on apt.** Upstream's `wezterm` stable package is stuck on `20240203`; `scripts/wezterm.install.sh --check` now enforces `wezterm-nightly` on both machines.
- **Always smoke-test `wezterm start --always-new-process -- /bin/sh -c 'sleep 0.5'` after upgrading WezTerm or editing `wezterm.lua`.** It exercises the full GUI startup path without disturbing the active window and catches Lua runtime errors (`gui-startup`) as well as Wayland protocol kills.
- **Check `journalctl --user` for `wl_surface` errors whenever a Wayland GUI dies right after launch.** `Error while flushing display: Broken pipe (os error 32)` and `Protocol error (os error 71)` are two faces of the same compositor kill.
- **When `bootstrap.sh --check` flags `STALE stable wezterm` after rotation to `woodlawn`, run `scripts/wezterm.install.sh`.**
