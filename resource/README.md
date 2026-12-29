# Dotfiles

Two-machine (woodlawn ↔ linden) development environment configuration,
managed with GNU Stow. Agent-facing instructions live in `../AGENTS.md`.

## Layout

| Path | Purpose |
|---|---|
| `../AGENTS.md` | Agent instructions. Read first in an agent session. |
| `../dsh/` | DeepSeek harness + Kimi integration: scripts (npm, run from repo root), docs, vendor tarballs |
| `handoff/` | Continuation briefs, one small dated file per topic (`YYYYMMDD-<topic>.md`) |
| `todos/` | Open reminders and task lists, same datestamp convention |
| `machine-rotation/` | Woodlawn ↔ linden swap runbook (`README.md`) and per-machine facts (`MACHINES.md`) |
| `microphone/` | Whisper STT server (Rust) + pi voice client setup docs |
| `remote-boot/` | Wake-on-LAN and remote desktop runbook |
| `usage.md` | Usage notes |
| `../scripts/` | Install/setup scripts (`bootstrap.sh` composes them) |
| `../pi/` | pi stow package: `pi/.pi/` → `~/.pi` (providers, agent extensions). `stow pi` from the repo root. Skills are managed per project by Gix. No secrets |
| `../gemini/` | Antigravity CLI (`agy`) stow package: `gemini/.gemini/antigravity-cli/` → `~/.gemini/antigravity-cli/` (`settings.json`, `statusline.sh`). Deploy with `stow --no-folding gemini` so `~/.gemini` runtime state never folds into the repo. No secrets |
| `../nushell/`, `../nvim/`, `../shell/`, `../starship/`, `../tern/` | Per-tool stow packages (`tern` uses `--no-folding`) |
| `../gcloud/` | Google Cloud CLI portable properties (`properties.conf`, applied by `scripts/gcloud.config.sh`, not stowed) and per-machine auth docs. Packages live in `scripts/gcloud.requirements.txt` |
| `../ibkr-tws/` | TWS vmoptions override |

## Quick start (fresh machine)

```bash
git clone git@github.com:kyp0717/dotfiles.git ~/dotfiles
cd ~/dotfiles
./scripts/path.config.sh
./scripts/bootstrap.sh          # or run scripts individually

# Deploy tool configs
stow -d ~/dotfiles pi nushell shell starship
stow -d ~/dotfiles --no-folding gemini tern
stow -d ~/dotfiles nvim         # vanilla kickstart.nvim (git submodule)
```

Harness setup (dsh + pi) and the weekly machine swap:
`../dsh/README.md` and `machine-rotation/README.md`.

## Stow commands

```bash
stow -d ~/dotfiles <pkg>     # deploy
stow -D <pkg>                # remove
stow -R <pkg>                # restow
stow -n -v <pkg>             # dry run
```

pi providers and extensions deploy together: `stow -d ~/dotfiles pi`.
Skills deploy per project via `gix update` into `.agents/skills/`.
