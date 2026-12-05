# Migrations

One-time fixes that carry an existing install forward after an update, so a change in
layout or settings never breaks a desktop that was installed earlier.

`azog update` (and `./install.sh --refresh`) runs every pending migration in number order.
A fresh install records them all as done, because there is nothing old to carry forward.
Finished migrations are recorded in `~/.local/state/azog/migrations/`; the settings file
is copied to `~/.local/state/azog/migrations/backups/<time>/` before a run changes anything.

```bash
azog migrate            # run what is pending
azog migrate --status   # list each migration and whether it ran
azog migrate --dry-run  # show what would run
azog migrate --skip 0003   # record one as done without running it
```

## Writing one

- Name it `NNNN-short-name.sh` or `NNNN-short-name.py`, with the next free number. Never
  renumber or edit one that has shipped: add a new one instead.
- It must be safe to run twice and on a machine where the thing it fixes is already right.
- It runs from `$HOME` with these variables set: `AZOG_REPO`, `AZOG_CONFIG_DIR`,
  `AZOG_SETTINGS` (the `shell.json` path), `AZOG_STATE_DIR`, `AZOG_DATA_DIR`, `AZOG_CACHE_DIR`.
- Shell migrations run under `bash -euo pipefail`; Python ones under `python3 -I`.
- Exit non-zero to stop: later migrations wait until this one succeeds or is skipped.
- Do not touch files the user wrote unless the migration exists to fix them, and keep a copy
  beside them when it does.
