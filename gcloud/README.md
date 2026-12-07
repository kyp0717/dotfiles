# Google Cloud CLI (`gcloud`) package

Google Cloud CLI installation and portable defaults for both machines
(`woodlawn` and `linden`).

## Layout

- `properties.conf` — portable non-secret `gcloud` properties
  (`section/property = value`), applied by `scripts/gcloud.config.sh`.
- `../scripts/gcloud.requirements.txt` — APT packages installed from
  Google's signed APT repo (default: `google-cloud-cli`; add optional
  components such as `google-cloud-cli-gke-gcloud-auth-plugin` here).
- `../scripts/gcloud.install.sh` — sets up Google's APT keyring and repo
  and installs everything in `gcloud.requirements.txt` (`--check` is
  read-only).
- `../scripts/gcloud.config.sh` — applies `properties.conf` via
  `gcloud config set` (`--check` reads `~/.config/gcloud/configurations/`
  directly without mutating state or creating gcloud logs).

## Why not stowed

`~/.config/gcloud/` stores per-machine OAuth tokens (`credentials.db`,
`access_tokens.db`), Application Default Credentials
(`application_default_credentials.json`), logs, and
`configurations/config_default`, which `gcloud config set` rewrites
atomically (breaking symlinks). Applying portable keys via
`scripts/gcloud.config.sh` keeps non-secret defaults in sync without
touching credentials or machine-local auth state.

## Per-machine setup (woodlawn and linden)

1. Install the APT package(s) (needs `sudo` once per machine):
   ```bash
   cd ~/dotfiles
   scripts/gcloud.install.sh
   ```
2. Apply portable non-secret defaults:
   ```bash
   scripts/gcloud.config.sh
   ```
3. Authenticate this machine (never copy `~/.config/gcloud/` between
   machines and never commit credentials):
   ```bash
   gcloud auth login
   # Optional, for local SDKs / client libraries:
   gcloud auth application-default login
   # Optional, if you prefer the interactive wizard:
   gcloud init
   ```
4. Verify parity:
   ```bash
   scripts/gcloud.install.sh --check
   scripts/gcloud.config.sh --check
   ```

## Shell integration

- **PATH**: `/usr/bin/gcloud`, `/usr/bin/gsutil`, and `/usr/bin/bq` are
  installed system-wide by the APT package, so both `bash` and `nushell`
  pick them up with no PATH edits.
- **Bash completions**: shipped by the APT package under
  `/usr/share/bash-completion/completions/gcloud` and loaded by
  `shell/.bashrc`.
- **Starship prompt**: `[gcloud]` is already configured in
  `starship/starship.toml`.
