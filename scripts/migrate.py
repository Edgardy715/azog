#!/usr/bin/env python3
"""Numbered migrations: one-time fixes that carry an existing install forward after an update.

Each file in migrations/ is named NNNN-short-name.sh or NNNN-short-name.py and runs once, in
number order. A finished migration is recorded as an empty file in
$XDG_STATE_HOME/azog/migrations/, so it never runs again. A fresh install records every existing
migration as done, because there is nothing old to carry forward.

    scripts/migrate.py            run what is pending (stops at the first failure)
    scripts/migrate.py --status   list each migration and whether it ran
    scripts/migrate.py --dry-run  show what would run
    scripts/migrate.py --skip NAME   record one as done without running it
    scripts/migrate.py --baseline    record every migration as done (fresh install)
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
FOLDER = REPO / 'migrations'
NAME = re.compile(r'^(\d{4})-[a-z0-9][a-z0-9-]*\.(sh|py)$')


def xdg(name, default):
    return Path(os.environ.get('XDG_' + name + '_HOME') or Path.home() / default)


def ledger():
    return xdg('STATE', '.local/state') / 'azog/migrations'


def available(folder=FOLDER):
    if not folder.is_dir():
        return []
    found = sorted(path for path in folder.iterdir() if NAME.match(path.name) and path.is_file())
    numbers = [NAME.match(path.name).group(1) for path in found]
    duplicate = {number for number in numbers if numbers.count(number) > 1}
    if duplicate:
        raise ValueError('Two migrations share a number: ' + ', '.join(sorted(duplicate)))
    return found


def done(path):
    return (ledger() / path.name).exists()


def record(path):
    ledger().mkdir(parents=True, exist_ok=True)
    (ledger() / path.name).touch()


def pending(folder=FOLDER):
    return [path for path in available(folder) if not done(path)]


def baseline(folder=FOLDER):
    for path in available(folder):
        record(path)


def environment():
    config = xdg('CONFIG', '.config')
    return dict(os.environ,
                AZOG_REPO=str(REPO),
                AZOG_CONFIG_DIR=str(config / 'azog'),
                AZOG_SETTINGS=os.environ.get('AZOG_CONFIG') or str(config / 'azog/shell.json'),
                AZOG_STATE_DIR=str(xdg('STATE', '.local/state') / 'azog'),
                AZOG_DATA_DIR=str(xdg('DATA', '.local/share') / 'azog'),
                AZOG_CACHE_DIR=str(xdg('CACHE', '.cache') / 'azog'))


def back_up_settings(env):
    """Copy the settings file aside before the first migration of a run touches anything."""
    settings = Path(env['AZOG_SETTINGS'])
    if not settings.is_file():
        return None
    folder = ledger() / 'backups' / time.strftime('%Y%m%d-%H%M%S')
    folder.mkdir(parents=True, exist_ok=True)
    shutil.copy2(settings, folder / settings.name)
    return folder


def command(path):
    if path.suffix == '.py':
        return [sys.executable, '-I', str(path)]
    return ['bash', '-euo', 'pipefail', str(path)]


def run(folder=FOLDER, dry=False, out=print):
    """Run pending migrations in order. Returns the failed migration's name, or None."""
    todo = pending(folder)
    if not todo:
        return None
    if dry:
        for path in todo:
            out(f'would run {path.name}')
        return None
    env = environment()
    saved = back_up_settings(env)
    if saved:
        out(f'Settings backed up to {saved}')
    for path in todo:
        out(f'Migration {path.name}')
        result = subprocess.run(command(path), env=env, cwd=Path.home(), check=False)
        if result.returncode != 0:
            out(f'Migration {path.name} failed (exit {result.returncode}); later ones were not run.')
            return path.name
        record(path)
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--status', action='store_true', help='List migrations and whether each ran')
    mode.add_argument('--dry-run', action='store_true', help='Show what would run without running it')
    mode.add_argument('--skip', metavar='NAME', help='Record one migration as done without running it')
    mode.add_argument('--baseline', action='store_true', help='Record every migration as done')
    args = parser.parse_args()
    if args.status:
        migrations = available()
        if not migrations:
            print('No migrations.')
        for path in migrations:
            print(('done     ' if done(path) else 'pending  ') + path.name)
        return 0
    if args.baseline:
        baseline()
        return 0
    if args.skip:
        match = [path for path in available() if args.skip in (path.name, path.stem, path.name[:4])]
        if len(match) != 1:
            print(f'No single migration matches {args.skip!r}; see --status.', file=sys.stderr)
            return 2
        record(match[0])
        print(f'Skipped {match[0].name}')
        return 0
    failed = run(dry=args.dry_run)
    if failed:
        print(f'Fix the problem and run azog migrate again, or skip it with azog migrate --skip {failed[:4]}.',
              file=sys.stderr)
        return 1
    if not args.dry_run:
        print('Migrations up to date.')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError) as error:
        print(f'Migration failed: {error}', file=sys.stderr)
        sys.exit(1)
