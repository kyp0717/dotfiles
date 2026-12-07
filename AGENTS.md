# Agent Instructions: dotfiles

This repo is the two-machine (woodlawn ↔ linden) configuration for the
agent harnesses and the desktop environment.

## Why two machines

The user lives in two places, alternating roughly every other week:
woodlawn is in Boston, linden is in CT. Each machine stays in its
location; the user works on whichever machine is local that week. The
machines are never online at the same time and never share a LAN, and
this will not change. Consequences:

- Nothing may assume both machines are reachable to each other, and no
  peer-to-peer sync (Syncthing alone, SSHFS, rsync over SSH) works
  unless an always-on third point is added. Any shared-state design
  needs a store that outlives each machine's offline periods.
- Git (pushed at the end of a work session) is the primary channel for
  carrying work between the machines.
- Per-machine state listed in `resource/machine-rotation/MACHINES.md`
  must be re-established on each machine; nothing transfers by itself.

## Core requirement: two-machine rotation

woodlawn and linden swap roles every 2 weeks. **Every tracked file must
work on both machines unmodified.** Accommodate differences by probing
at runtime (hostname switch, `command -v`, filesystem checks) or by
per-machine facts in `resource/machine-rotation/MACHINES.md`; never by
hardcoding one machine's paths, binary locations, or hardware in a
tracked file. If a config cannot be made portable, it is per-machine
state: keep it out of git and document the recreate steps. A change
that works only on the machine you are on is broken by definition; the
other machine inherits it at the next rotation.

**First action in every session here: read the handoff files in
`resource/handoff/` in full, then scan `resource/todos/` for open
items.** They are the continuation brief: current
live state per machine, pending follow-ups, repo layout. Work in this
repo without them breaks things the briefs already explain. If one names
a "next machine" section for the machine you are on, do those steps
before anything else.

## Layout

- `pi/` — stow package for pi itself, same pattern as `nushell/`,
  `wezterm/`, `starship/`: `stow pi` from the repo root links its
  contents into `~` — `pi/.pi/` → `~/.pi` (providers, agent extensions,
  settings, and local skills). All local pi skills live in
  `pi/.pi/agent/skills/`, stowed to `~/.pi/agent/skills/`. The canonical
  pstack is the
  third-party git package `github.com/michael-denyer/pstack-claude`
  (the actively maintained port: skills plus a pi extension that adds
  the subagent, question, and wake-up tools; tracks upstream
  `cursor/plugins`), pinned `@v0.9.132` in `scripts/pi.requirements.txt`
  and installed per machine by `scripts/pi.install.sh` (which also
  installs the pinned harness). It lives in `~/.pi/agent/git/`:
  third-party code, not repo content. The earlier `pi-pstack` npm
  port (`@0.1.0`) was abandoned upstream and removed on 2026-11-06;
  `pi.install.sh` deletes it if found. Its model config is the stowed
  sheet `pi/.pi/agent/pstack-models.md`: the `pi models:` line remaps
  the Claude aliases onto kimi-coding/deepseek models, required because
  neither machine has anthropic credentials (see
  `resource/lessons/edge.20261106.pstack-pi-model-remap.md`). No secrets:
  nothing with credentials, sessions, or auth may be tracked.
  `~/.pi/agent/settings.json` is NOT stowed — it is merged by
  `scripts/settings.config.sh` from `pi/settings.base.json` (portable
  theme/provider/model prefs), preserving machine-local state
  (`lastChangelogVersion`, `extensionChangelogVersions`, and `packages`
  managed by `scripts/pi.install.sh`).
- `dsh/` — the DeepSeek harness + Kimi integration: `dsh/scripts/`
  (npm scripts, run from the repo root), `dsh/docs/`, `dsh/skills/`,
  `dsh/vendor/`.
- `resource/` — all docs and operational state:
  - `handoff/` — continuation briefs (see convention below).
  - `todos/` — open reminders and task lists (same convention).
  - `lessons/` — durable knowledge earned from incidents (`domain.*` /
    `edge.*` files, written per the `lesson-learned` skill).
  - `machine-rotation/` — the woodlawn ↔ linden swap runbook and
    per-machine facts (`MACHINES.md`).
  - `microphone/` — the whisper STT server (Rust). Kept out of the stow
    package; its `target/`, model, and logs are gitignored.
  - `remote-boot/` — Wake-on-LAN and remote desktop runbook.
  - `docs/` — harness-agnostic docs (`POTETO-SKILLS-WORKFLOW.md`).
  - `README.md`, `usage.md` — repo overview and usage notes.
- `scripts/` — `bootstrap.sh` composes the machine setup: `*.install.sh`
  scripts put software on the machine, `*.config.sh` scripts shape
  settings (`stow.config.sh`, `settings.config.sh`, `gcloud.config.sh`,
  `dsh.config.sh`, `whisper.config.sh`, `path.config.sh`, `udev.config.sh`),
  and every step supports read-only `--check`. `bootstrap.sh --check` is
  the full parity report across installs, symlinks, merged JSON settings,
  gcloud, dsh, and whisper.
- Tool stow packages: `pi/`, `gemini/`, `nushell/`, `nvim/`, `shell/`,
  `starship/`, `wezterm/`; `ibkr-tws/` holds the TWS vmoptions override;
  `zed/` holds `zed/settings.base.json` (merged by
  `scripts/settings.config.sh`, not stowed); `gcloud/` holds portable
  non-secret gcloud properties (`gcloud/properties.conf`, applied by
  `scripts/gcloud.config.sh`, not stowed because `~/.config/gcloud/`
  holds per-machine OAuth/ADC credentials and atomic INI writes).
  `gemini/` deploys Antigravity CLI (`agy`) config: `statusline.sh` is
  stowed via `scripts/stow.config.sh` (`stow --no-folding gemini` so
  stow never folds `~/.gemini` runtime state/OAuth tokens into the repo),
  while `~/.gemini/antigravity-cli/settings.json` is merged from
  `gemini/settings.base.json` by `scripts/settings.config.sh` (unions
  `permissions.allow`, preserves machine-local `trustedWorkspaces`,
  enforces `0600`). No secrets in `gemini/`.
  `alpaca/` holds the Alpaca credentials template and setup docs; the
  real `~/.alpaca.env` is per-machine state (secrets never tracked),
  loaded by a runtime guard in `nushell/.config/nushell/config.nu`.

## Rules

- **Install binaries, never build from source when a binary exists.**
  Install scripts download official release tarballs, use apt, or use
  pinned npm specs. Compiling on the machine is slow, diverges across
  woodlawn/linden (toolchain drift), and adds a failure surface. Named
  exception: the whisper server has no published binary, so
  `resource/microphone/rust-whisper-server/run.sh` builds it with
  cargo — an exception is stated in the script header, never silent.
- **Capture lessons with the `lesson-learned` skill.** Any incident,
  human correction, edge case, or project domain knowledge that cost
  time to discover gets captured and routed per that skill: structural
  fix first, `resource/lessons/` file (`domain.`/`edge.`) for durable
  knowledge, dated handoff/todo unit for continuation state. Then
  commit and push. When working in a subsystem, scan `resource/lessons/`
  for related entries first.
- **Machines are NOT clones.** `git pull` syncs the repo, never the
  machine. Per-machine state must be re-established on each machine and
  never assumed to transfer: credentials and API keys, systemd user
  units, gitignored builds and models (whisper `target/`,
  `ggml-base.bin`), npm-installed pi packages, udev rules, apt
  packages. After any rotation, fresh clone, or re-clone, run
  `scripts/bootstrap.sh --check` plus the whisper recovery checklist in
  `resource/lessons/edge.20261022.check-mode-deleted-the-repo.md`.
  The full synced-vs-per-machine table lives in
  `resource/machine-rotation/README.md`.
- **Commit everything portable to git.** Per-machine state stays out of
  git and must have documented recreate steps.
- **Web research goes through the `brave-search` skill.** Any task
  needing search or page content uses the local skill at
  `~/.pi/agent/skills/brave-search/` (`search.js` / `content.js` with
  `BRAVE_API_KEY`), not ad-hoc curl or browser fetching. The key is
  per-machine state in `~/.profile`.
- **Handoff and todo files: many small units, not one growing file.**
  Write them as `YYYYMMDD-<topic>.md` inside `resource/handoff/` and
  `resource/todos/`. The split: handoff is session continuation (what
  happened, next-machine steps); todos is open tasks and reminders not
  tied to one session. A new session reads the newest datestamp first;
  retire a unit when its items are done rather than appending forever.
- **Persist open tasks before ending a session.** In-chat task lists
  die with the session. Any task or reminder still open goes into
  `resource/todos/` as a dated unit; a task not written there is
  forgotten.
- **Two skill sets, two owners, both independent.** pi's local set is
  `pi/.pi/agent/skills/` (stowed to `~/.pi/agent/skills/` by `stow pi`);
  the canonical pstack is the `pstack-claude` git package (pinned in
  `scripts/pi.requirements.txt`, installed by `scripts/pi.install.sh`
  on each machine). dsh's set
  is `dsh/skills/` (installed to `~/.dsh/skills/` by
  `npm run skills:install`), still the vendored pstack copy — dsh has
  no package mechanism. Never point one harness at the other's
  directory.
- pi config, skills, and extensions deploy with one command:
  `stow pi` from the repo root. dsh scripts run with npm from the repo
  root (`npm run dsh:setup`, `npm run skills:install`, …).
- **Change pi/gemini/zed config in the repo, then apply. Never edit live files as the source of truth.**
  Stowed files (provider configs in `pi/.pi/providers/`, agent extensions,
  skills, `statusline.sh`, `wezterm/`, `nushell/`, `nvim/`, `starship/`)
  are edited inside `~/dotfiles` and deployed with `scripts/stow.config.sh`.
  App-mutated JSON settings (`gemini/settings.base.json`,
  `pi/settings.base.json`, `zed/settings.base.json`) are edited inside
  `~/dotfiles` and reconciled with `scripts/settings.config.sh` (which
  merges portable baselines and preserves machine-local keys).
- Never hardcode machine-specific paths in tracked files; woodlawn and
  linden differ (see `resource/machine-rotation/MACHINES.md`).
- **Real files live in `~/dotfiles`; symlinks live outside it (except merged JSON settings).**
  Stow turns the repo into the source of truth for static/code configs:
  anything in `~` from a stowed package is a symlink pointing into
  `~/dotfiles`, never a copy. The explicit exception is the three
  app-mutated JSON files listed in `scripts/settings.manifest.json`
  (`gemini`, `pi`, `zed`), which are regular files reconciled from
  `settings.base.json` so apps cannot break symlinks or cause git churn.
