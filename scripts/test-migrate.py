#!/usr/bin/env python3
"""Migration runner contract: order, run-once, stop on failure, skip, baseline, settings backup."""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / 'scripts'))
import migrate  # noqa: E402


class MigrateTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix='azog-migrate-test-')
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.folder = self.root / 'migrations'
        self.folder.mkdir()
        self.log = self.root / 'log'
        saved = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        os.environ.update(HOME=str(self.root / 'home'), XDG_STATE_HOME=str(self.root / 'state'),
                          XDG_CONFIG_HOME=str(self.root / 'config'), MIGRATE_LOG=str(self.log))
        os.environ.pop('AZOG_CONFIG', None)
        (self.root / 'home').mkdir()
        self.lines = []

    def add(self, name, body):
        (self.folder / name).write_text(body)

    def ran(self):
        return self.log.read_text().split() if self.log.exists() else []

    def run_pending(self, **kwargs):
        return migrate.run(self.folder, out=self.lines.append, **kwargs)

    def test_runs_in_number_order_once(self):
        self.add('0002-second.sh', 'echo second >> "$MIGRATE_LOG"\n')
        self.add('0001-first.py', 'import os\nopen(os.environ["MIGRATE_LOG"], "a").write("first\\n")\n')
        self.add('notes.txt', 'not a migration')
        self.assertIsNone(self.run_pending())
        self.assertEqual(self.ran(), ['first', 'second'])
        self.assertIsNone(self.run_pending())
        self.assertEqual(self.ran(), ['first', 'second'])
        self.add('0003-third.sh', 'echo third >> "$MIGRATE_LOG"\n')
        self.run_pending()
        self.assertEqual(self.ran(), ['first', 'second', 'third'])

    def test_failure_stops_and_retries_later(self):
        self.add('0001-breaks.sh', 'test -e "$HOME/fixed"\necho one >> "$MIGRATE_LOG"\n')
        self.add('0002-after.sh', 'echo two >> "$MIGRATE_LOG"\n')
        self.assertEqual(self.run_pending(), '0001-breaks.sh')
        self.assertEqual(self.ran(), [])
        (self.root / 'home/fixed').touch()
        self.assertIsNone(self.run_pending())
        self.assertEqual(self.ran(), ['one', 'two'])

    def test_baseline_records_without_running(self):
        self.add('0001-old.sh', 'echo old >> "$MIGRATE_LOG"\n')
        migrate.baseline(self.folder)
        self.add('0002-new.sh', 'echo new >> "$MIGRATE_LOG"\n')
        self.run_pending()
        self.assertEqual(self.ran(), ['new'])

    def test_dry_run_changes_nothing(self):
        self.add('0001-a.sh', 'echo a >> "$MIGRATE_LOG"\n')
        self.run_pending(dry=True)
        self.assertEqual(self.ran(), [])
        self.assertEqual([path.name for path in migrate.pending(self.folder)], ['0001-a.sh'])

    def test_settings_are_backed_up_and_variables_set(self):
        settings = self.root / 'config/azog/shell.json'
        settings.parent.mkdir(parents=True)
        settings.write_text('{"version": 1}')
        self.add('0001-edit.sh', 'echo "$AZOG_SETTINGS $AZOG_CONFIG_DIR" >> "$MIGRATE_LOG"\n'
                                  'echo changed > "$AZOG_SETTINGS"\n')
        self.run_pending()
        self.assertEqual(self.ran(), [str(settings), str(settings.parent)])
        backups = list((self.root / 'state/azog/migrations/backups').glob('*/shell.json'))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(), '{"version": 1}')

    def test_duplicate_numbers_are_refused(self):
        self.add('0001-a.sh', 'true\n')
        self.add('0001-b.sh', 'true\n')
        with self.assertRaises(ValueError):
            self.run_pending()

    def test_shipped_migrations_are_well_formed(self):
        for path in migrate.available():
            if path.suffix == '.sh':
                subprocess.run(['bash', '-n', str(path)], check=True)
            else:
                compile(path.read_text(), str(path), 'exec')


if __name__ == '__main__':
    unittest.main()
