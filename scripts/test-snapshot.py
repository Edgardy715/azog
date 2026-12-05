#!/usr/bin/env python3
"""snapshot.sh contract with fake snapper/findmnt/sudo: snapshots each config, never fails the update."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SCRIPT = REPO / 'scripts/snapshot.sh'

SNAPPER = '''#!/bin/sh
echo "$*" >> "$LOG"
[ -n "$SNAPPER_NEEDS_ROOT" ] && [ -z "$AS_ROOT" ] && exit 1
case "$*" in
  *list-configs*) printf '%s' "$CONFIGS" ;;
  *"-c home create"*) [ -n "$HOME_FAILS" ] && exit 1; echo 8 ;;
  *create*) echo 41 ;;
esac
'''


class SnapshotTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix='azog-snapshot-test-')
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.log = self.root / 'log'
        self.stub('snapper', SNAPPER)
        self.stub('findmnt', '#!/bin/sh\necho "$FSTYPE"\n')
        self.stub('sudo', '#!/bin/sh\necho "sudo $*" >> "$LOG"\nwhile [ "${1#-}" != "$1" ]; do shift; done\n'
                          'AS_ROOT=1 exec "$@"\n')
        self.env = dict(os.environ, PATH=f'{self.bin}:/usr/bin:/bin', LOG=str(self.log), FSTYPE='btrfs',
                        CONFIGS='root\nhome\n', HOME=str(self.root))
        self.env.pop('SUDO_ASKPASS', None)

    def stub(self, name, body):
        path = self.bin / name
        path.write_text(body)
        path.chmod(0o755)

    def run_script(self, **env):
        result = subprocess.run(['bash', str(SCRIPT), 'Azog: test'], env={**self.env, **env}, text=True,
                                capture_output=True, stdin=subprocess.DEVNULL)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result

    def calls(self):
        return self.log.read_text() if self.log.exists() else ''

    def test_snapshots_every_config_with_number_cleanup(self):
        out = self.run_script().stdout
        self.assertEqual(out.split('\n')[:2], ['==> root: 41', '==> home: 8'])
        self.assertIn('-c root create --cleanup-algorithm number --print-number --description Azog: test',
                      self.calls())

    def test_not_btrfs_or_no_snapper_does_nothing(self):
        self.assertEqual(self.run_script(FSTYPE='ext4').stdout, '')
        self.assertEqual(self.calls(), '')
        (self.bin / 'snapper').unlink()
        self.assertEqual(self.run_script().stdout, '')

    @unittest.skipIf(os.geteuid() == 0, 'root never needs sudo')
    def test_falls_back_to_sudo_through_the_password_pill(self):
        askpass = self.root / '.local/bin/azog-sudo-askpass'
        askpass.parent.mkdir(parents=True)
        askpass.write_text('#!/bin/sh\n')
        askpass.chmod(0o755)
        out = self.run_script(SNAPPER_NEEDS_ROOT='1').stdout
        self.assertIn('==> root: 41', out)
        self.assertIn('sudo -A snapper', self.calls())

    def test_a_failed_snapshot_only_warns(self):
        result = self.run_script(HOME_FAILS='1')
        self.assertIn('==> root: 41', result.stdout)
        self.assertIn("could not snapshot 'home'", result.stderr)

    def test_can_be_turned_off(self):
        self.assertIn('skipped', self.run_script(AZOG_SNAPSHOT='0').stdout)
        self.assertEqual(self.calls(), '')


if __name__ == '__main__':
    unittest.main()
