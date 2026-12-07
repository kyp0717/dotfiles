# 2026-12-06 — Google Cloud CLI (`gcloud`) dotfiles integration

Date: 2026-12-06. Machine: `linden`.

## What changed

1. **APT package installer** (`scripts/gcloud.install.sh` + `scripts/gcloud.requirements.txt`):
   - Configures Google's signed APT keyring (`/usr/share/keyrings/cloud.google.gpg`) and source list (`/etc/apt/sources.list.d/google-cloud-sdk.list`) idempotently.
   - Installs every package listed in `scripts/gcloud.requirements.txt` (default: `google-cloud-cli`; add optional components like `google-cloud-cli-gke-gcloud-auth-plugin` there).
   - Supports read-only `--check`.
2. **Portable non-secret config** (`gcloud/properties.conf`, `gcloud/README.md`, `scripts/gcloud.config.sh`):
   - `~/.config/gcloud/` is intentionally NOT stowed because it stores per-machine OAuth/ADC credentials (`credentials.db`, `access_tokens.db`, `application_default_credentials.json`) and `gcloud config set` rewrites INI files atomically.
   - `scripts/gcloud.config.sh` applies portable defaults from `gcloud/properties.conf` (currently `core/disable_usage_reporting = true`; uncomment `core/project`, `compute/region`, `compute/zone` to share defaults across machines).
   - `scripts/gcloud.config.sh --check` parses `~/.config/gcloud/configurations/config_<active>` directly via `python3` (strictly read-only; does not invoke `gcloud` or create logs) and warns if `credentials.db` is absent.
3. **Bootstrap & docs**:
   - Wired `gcloud.install.sh` and `gcloud.config.sh` into `scripts/bootstrap.sh`.
   - Documented `gcloud/` in `AGENTS.md`, `scripts/stow.config.sh`, `resource/README.md`, and `resource/machine-rotation/README.md`.

## Live state on `linden`

- Installed `google-cloud-cli` (`594.0.1-0`, bundled Python `3.14.9`) via `scripts/gcloud.install.sh`.
- Applied portable config via `scripts/gcloud.config.sh` (`core/disable_usage_reporting = true`).
- Authenticated per-machine account (`gcloud auth login`); `gcloud projects list` verified live GCP API connectivity.
- `scripts/gcloud.install.sh --check` and `scripts/gcloud.config.sh --check` both pass.

## Next machine (`woodlawn`)

After `git pull` in `~/dotfiles`:

```bash
cd ~/dotfiles
scripts/gcloud.install.sh
scripts/gcloud.config.sh
gcloud auth login
# Optional: gcloud auth application-default login
scripts/bootstrap.sh --check
```
