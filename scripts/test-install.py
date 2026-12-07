#!/usr/bin/env python3
"""Installer contract tests: every write and command mock stays inside a temporary HOME."""
import json
import os
import pwd
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


class InstallerTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='azog-install-test-')
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name) / 'home with spaces'
        self.home.mkdir()
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / 'config space'),
                        XDG_CACHE_HOME=str(self.home / 'cache'), XDG_DATA_HOME=str(self.home / 'data'),
                        XDG_STATE_HOME=str(self.home / 'state'), XDG_RUNTIME_DIR=str(self.home / 'runtime'))
        self.config, self.cache, self.data, self.state = [Path(self.env['XDG_' + key + '_HOME'])
                                                       for key in ('CONFIG', 'CACHE', 'DATA', 'STATE')]
        self.bin = self.home / 'bin'
        self.bin.mkdir()
        commands = ['qs', 'quickshell', 'hyprctl', 'matugen', 'magick', 'awww', 'playerctl', 'wl-copy', 'wl-paste', 'cliphist', 'brightnessctl', 'wpctl', 'pactl', 'nmcli', 'notify-send', 'flock', 'ninja', 'c++']
        for name in commands:
            self.stub(name, '#!/bin/sh\nexit 0\n')
        self.stub('cmake', '''#!/usr/bin/python3
import os, pathlib, sys
if os.environ.get('FAIL_BUILD'): sys.exit(19)
args = sys.argv[1:]
if '-B' in args:
    root = pathlib.Path(args[args.index('-B') + 1]) / 'Wpscan'
    root.mkdir(parents=True)
    (root / 'qmldir').write_text('module Wpscan\\n')
    (root / 'libwpscanplugin.so').write_bytes(b'mocked plugin')
''')
        (self.bin / 'python3').symlink_to(sys.executable)
        self.env['PATH'] = str(self.bin) + ':/usr/bin:/bin'

    def stub(self, name, content):
        path = self.bin / name
        path.write_text(content)
        path.chmod(0o755)

    def run_install(self, *args, success=True, env=None):
        result = subprocess.run([str(REPO / 'install.sh'), *args], env=env or self.env,
                                text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result

    def test_fresh_repeat_check_and_uninstall(self):
        self.run_install()
        manifest = self.state / 'azog/install-manifest.json'
        first = manifest.read_bytes()
        for root in (self.config, self.cache, self.data, self.state):
            self.assertEqual((root / 'isla').resolve(), root / 'azog')
        self.assertEqual((self.config / 'quickshell/azog').resolve(), REPO / 'bar')
        self.assertEqual((self.config / 'hypr/azog.lua').resolve(), REPO / 'hypr/.config/hypr/azog.lua')
        self.assertEqual((self.config / 'hypr/azog-dialogs.lua').resolve(), REPO / 'hypr/.config/hypr/azog-dialogs.lua')
        self.assertTrue((self.data / 'azog/qml/Wpscan/qmldir').is_file())
        self.run_install('--refresh')
        self.assertEqual(manifest.read_bytes(), first)
        before = manifest.stat().st_mtime_ns
        self.run_install('--check')
        self.assertEqual(manifest.stat().st_mtime_ns, before)
        (self.config / 'azog/user.json').write_text('keep')
        self.run_install('--uninstall')
        self.assertFalse((self.config / 'quickshell/azog').is_symlink())
        self.assertEqual((self.config / 'azog/user.json').read_text(), 'keep')
        self.assertTrue((self.data / 'azog/qml/Wpscan/qmldir').exists())
        self.run_install('--uninstall')

    def test_old_bar_link_is_retired(self):
        self.run_install()
        manifest = self.state / 'azog/install-manifest.json'
        old = self.config / 'quickshell/bar'
        old.symlink_to(REPO / 'bar', target_is_directory=True)
        record = json.loads(manifest.read_text())
        record['links'].append({'path': str(old), 'target': str(REPO / 'bar')})
        manifest.write_text(json.dumps(record))
        self.run_install('--refresh')
        self.assertFalse(old.is_symlink())
        self.assertEqual((self.config / 'quickshell/azog').resolve(), REPO / 'bar')
        self.run_install('--uninstall')

    def test_conflict_preflight_replace_restore(self):
        conflict = self.config / 'matugen/config.toml'
        conflict.parent.mkdir(parents=True)
        conflict.write_text('user config')
        unrelated = conflict.parent / 'unrelated.txt'
        unrelated.write_text('untouched')
        self.run_install('--skip-build', success=False)
        self.assertFalse((self.config / 'quickshell').exists())
        self.run_install('--skip-build', '--replace')
        self.assertTrue(conflict.is_symlink())
        self.run_install('--uninstall')
        self.assertEqual(conflict.read_text(), 'user config')
        self.assertEqual(unrelated.read_text(), 'untouched')

    def test_foreign_legacy_symlink(self):
        self.config.mkdir()
        foreign = self.home / 'foreign'
        foreign.mkdir()
        (foreign / 'keep').write_text('untouched')
        old = self.config / 'isla'
        old.symlink_to(foreign)
        self.run_install('--skip-build', success=False)
        self.run_install('--skip-build', '--replace')
        self.assertEqual(old.resolve(), self.config / 'azog')
        self.run_install('--uninstall')
        self.assertEqual(old.resolve(), foreign)
        self.assertEqual((foreign / 'keep').read_text(), 'untouched')

    def test_migrate_legacy_directories(self):
        for root in (self.config, self.cache, self.data, self.state):
            (root / 'isla').mkdir(parents=True)
            (root / 'isla/keep').write_text('old data')
        self.run_install('--skip-build')
        self.run_install('--skip-build', '--check')
        self.run_install('--uninstall')
        for root in (self.config, self.cache, self.data, self.state):
            self.assertEqual((root / 'azog/keep').read_text(), 'old data')

    def test_uninstall_restores_gtk_dark_preference(self):
        mine = self.config / 'gtk-3.0/settings.ini'
        mine.parent.mkdir(parents=True)
        original = '[Settings]\ngtk-theme-name=Mine\ngtk-application-prefer-dark-theme=0\n'
        mine.write_text(original)
        absent = self.config / 'gtk-4.0/settings.ini'
        self.run_install('--skip-build')
        # What the shell writes on a palette change.
        mine.write_text(original.replace('theme=0', 'theme=1'))
        absent.parent.mkdir(parents=True)
        absent.write_text('[Settings]\ngtk-application-prefer-dark-theme=1\n')
        self.run_install('--refresh', '--skip-build')
        self.run_install('--uninstall')
        self.assertEqual(mine.read_text(), original)
        self.assertFalse(absent.parent.exists())

    def test_uninstall_removes_only_the_gtk_key_it_added(self):
        plain = self.config / 'gtk-3.0/settings.ini'
        bare = self.config / 'gtk-4.0/settings.ini'
        for path, text in ((plain, '[Settings]\ngtk-theme-name=Mine\n'), (bare, '# note\n')):
            path.parent.mkdir(parents=True)
            path.write_text(text)
        self.run_install('--skip-build')
        plain.write_text('[Settings]\ngtk-application-prefer-dark-theme=1\ngtk-theme-name=Mine\n')
        bare.write_text('# note\n\n[Settings]\ngtk-application-prefer-dark-theme=1\n')
        self.run_install('--uninstall')
        self.assertEqual(plain.read_text(), '[Settings]\ngtk-theme-name=Mine\n')
        self.assertEqual(bare.read_text(), '# note\n')

    def test_changed_owned_link_is_retained_and_uninstall_resumes(self):
        conflict = self.config / 'matugen/config.toml'
        conflict.parent.mkdir(parents=True)
        conflict.write_text('original')
        self.run_install('--skip-build', '--replace')
        command = self.home / '.local/bin/azog'
        command.unlink()
        command.write_text('user replacement')
        self.run_install('--skip-build', '--replace', success=False)
        self.run_install('--uninstall', success=False)
        self.assertEqual(command.read_text(), 'user replacement')
        self.assertEqual(conflict.read_text(), 'original')
        command.unlink()
        self.run_install('--uninstall')
        self.assertEqual(conflict.read_text(), 'original')

    def test_build_failure_propagates_and_can_retry(self):
        env = dict(self.env, FAIL_BUILD='1')
        self.run_install(success=False, env=env)
        self.assertTrue((self.state / 'azog/install-manifest.json').is_file())
        self.run_install('--refresh')
        self.run_install('--check')
        self.run_install(success=False, env=env)
        self.assertTrue((self.data / 'azog/qml/Wpscan/qmldir').is_file())

    def test_check_missing_is_read_only(self):
        self.run_install('--check', '--skip-build', success=False)
        self.assertEqual(sorted(p.name for p in self.home.iterdir()), ['bin'])

    def test_custom_home_default_xdg_and_dangling_conflict(self):
        env = {k: v for k, v in self.env.items() if not k.startswith('XDG_')}
        command = self.home / '.local/bin/azog'
        command.parent.mkdir(parents=True)
        command.symlink_to(self.home / 'missing')
        self.run_install('--skip-build', success=False, env=env)
        self.run_install('--skip-build', '--replace', env=env)
        self.run_install('--uninstall', env=env)
        self.assertTrue(command.is_symlink())
        self.assertEqual(os.readlink(command), str(self.home / 'missing'))

    def test_rust_opt_in_builds_all_helpers(self):
        self.stub('cargo', """#!/usr/bin/python3
import os, pathlib, sys
manifest = pathlib.Path(sys.argv[sys.argv.index('--manifest-path') + 1])
name = manifest.parent.name
home = pathlib.Path(os.environ['HOME'])
with (home / 'cargo.log').open('a') as log: log.write(name + '\\n')
if name in ('files-helper', 'perf-sampler'): sys.exit(0)
binary = {'audio-peak': 'libisla_audio_peak.so', 'cava-stream': 'isla-cava-stream',
          'clipboard-list': 'isla-clipboard-list', 'bridges': 'isla-bridges'}[name]
target = pathlib.Path(os.environ['CARGO_TARGET_DIR']) / 'release' / binary
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text('mock binary')
""")
        self.run_install('--skip-build', '--with-rust')
        self.assertEqual((self.home / 'cargo.log').read_text().splitlines(),
                         ['audio-peak', 'cava-stream', 'clipboard-list', 'bridges', 'files-helper', 'perf-sampler'])
        self.assertTrue((self.data / 'azog/bin/isla-clipboard-list').is_file())
        self.assertTrue((self.data / 'azog/bin/isla-bridges').is_file())

    def test_symlink_parent_never_mutates_another_checkout(self):
        self.config.mkdir()
        external = self.home / 'another checkout'
        external.mkdir()
        (external / 'config.toml').write_text('external config')
        (self.config / 'matugen').symlink_to(external)
        self.run_install('--skip-build', '--replace', success=False)
        self.assertEqual((external / 'config.toml').read_text(), 'external config')
        self.assertFalse((self.config / 'quickshell').exists())

    def test_native_build_parents_are_preflighted_without_mutation(self):
        cases = [('data', 'qml', 'build-wpscan.sh', []),
                 ('data', 'bin', 'build-cava-helper.sh', ['--skip-build', '--with-rust']),
                 ('data', 'lib', 'build-audio-peak.sh', ['--skip-build', '--with-rust']),
                 ('cache', 'clipboard-list-build', 'build-clipboard-list.sh', ['--skip-build', '--with-rust']),
                 ('cache', 'audio-peak-build/release', 'build-audio-peak.sh', ['--skip-build', '--with-rust'])]
        self.stub('cargo', '#!/bin/sh\nexit 0\n')
        for index, (root_name, relative, script, args) in enumerate(cases):
            for legacy in (False, True):
                with self.subTest(relative=relative, legacy=legacy):
                    home = self.home / f'case-{index}-{legacy}'
                    home.mkdir()
                    env = dict(self.env, HOME=str(home))
                    for key, suffix in [('CONFIG', 'config'), ('CACHE', 'cache'), ('DATA', 'data'), ('STATE', 'state')]:
                        env['XDG_' + key + '_HOME'] = str(home / suffix)
                    foreign = home / 'foreign'
                    foreign.mkdir()
                    (foreign / 'Wpscan').mkdir()
                    (foreign / 'Wpscan/sentinel').write_text('module retained')
                    for name in ('isla-cava-stream', 'isla-clipboard-list', 'isla-bridges', 'libisla_audio_peak.so'):
                        (foreign / name).write_text('binary retained')
                    link = home / root_name / ('isla' if legacy else 'azog') / relative
                    link.parent.mkdir(parents=True)
                    link.symlink_to(foreign)
                    before = self.snapshot(home)
                    self.run_install(*args, success=False, env=env)
                    self.assertEqual(self.snapshot(home), before)
                    result = subprocess.run(['sh' if script != 'build-wpscan.sh' else 'bash',
                                             str(REPO / 'scripts' / script)], env=env,
                                            capture_output=True, text=True, check=False)
                    self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertEqual(self.snapshot(home), before)

    @staticmethod
    def snapshot(home):
        return {str(path.relative_to(home)): ('link', os.readlink(path)) if path.is_symlink()
                else ('directory',) if path.is_dir() else ('file', path.read_bytes())
                for path in home.rglob('*')}

    def test_checkout_rust_target_symlinks_are_rejected(self):
        for helper in ('files-helper', 'perf-sampler'):
            with self.subTest(helper=helper):
                checkout = self.home / helper
                foreign = checkout / 'foreign'
                foreign.mkdir(parents=True)
                (foreign / 'sentinel').write_text('retained')
                target = checkout / 'bar/services' / helper / 'target'
                target.parent.mkdir(parents=True)
                target.symlink_to(foreign)
                before = self.snapshot(checkout)
                code = """import pathlib, runpy, sys
module = runpy.run_path(sys.argv[1])
module['validate_build_paths'].__globals__['REPO'] = pathlib.Path(sys.argv[2])
module['validate_build_paths']([sys.argv[3]], module['roots']())
"""
                result = subprocess.run([sys.executable, '-c', code, str(REPO / 'scripts/install.py'),
                                         str(checkout), helper], env=self.env, text=True,
                                        capture_output=True, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn('symlink', result.stderr)
                self.assertEqual(self.snapshot(checkout), before)

    def interrupt_install(self, hook, *args):
        code = """import os, pathlib, runpy, shutil, sys
hook, script, *args = sys.argv[1:]
sys.argv = [script, *args]
if hook == 'link':
    original = pathlib.Path.symlink_to
    def interrupted(path, *args, **kwargs):
        result = original(path, *args, **kwargs)
        if path.name == 'azog' and path.parent.name == 'bin': os._exit(47)
        return result
    pathlib.Path.symlink_to = interrupted
elif hook == 'backup':
    def interrupted(*args, **kwargs): os._exit(47)
    shutil.move = interrupted
runpy.run_path(script, run_name='__main__')
"""
        result = subprocess.run([sys.executable, '-c', code, hook, str(REPO / 'scripts/install.py'), *args],
                                env=self.env, text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 47, result.stdout + result.stderr)

    def test_interrupted_link_is_owned_on_retry_and_uninstall(self):
        self.interrupt_install('link', '--skip-build')
        command = self.home / '.local/bin/azog'
        self.assertTrue(command.is_symlink())
        self.run_install('--skip-build')
        self.run_install('--uninstall')
        self.assertFalse(command.is_symlink())

    def test_interrupted_link_is_owned_without_retry(self):
        self.interrupt_install('link', '--skip-build')
        self.run_install('--uninstall')
        self.assertFalse((self.home / '.local/bin/azog').is_symlink())

    def test_interrupted_backup_intent_can_retry(self):
        conflict = self.config / 'matugen/config.toml'
        conflict.parent.mkdir(parents=True)
        conflict.write_text('original config')
        self.interrupt_install('backup', '--skip-build', '--replace')
        self.assertEqual(conflict.read_text(), 'original config')
        self.run_install('--skip-build', '--replace')
        self.run_install('--uninstall')
        self.assertEqual(conflict.read_text(), 'original config')

    def test_interrupted_backup_intent_can_uninstall(self):
        conflict = self.config / 'matugen/config.toml'
        conflict.parent.mkdir(parents=True)
        conflict.write_text('original config')
        self.interrupt_install('backup', '--skip-build', '--replace')
        self.run_install('--uninstall')
        self.assertEqual(conflict.read_text(), 'original config')

    def prepare_full(self, layout='es'):
        """Mocks for sudo/pacman/systemctl/localectl/cargo; an existing palette skips Matugen."""
        self.stub('sudo', '#!/bin/sh\necho "$@" >> "$HOME/sudo.log"\n[ "$1" = test ] && exit 1\nexit 0\n')
        self.stub('pacman', '#!/bin/sh\nexit 0\n')
        self.stub('systemctl', '#!/bin/sh\n[ "$1" = is-enabled ] && [ "$3" = systemd-networkd.service ]\n')
        self.stub('localectl', f'#!/bin/sh\necho "   X11 Layout: {layout}"\n')
        self.stub('cargo', '''#!/usr/bin/python3
import os, pathlib, sys
name = pathlib.Path(sys.argv[sys.argv.index('--manifest-path') + 1]).parent.name
binary = {'audio-peak': 'libisla_audio_peak.so', 'cava-stream': 'isla-cava-stream',
          'clipboard-list': 'isla-clipboard-list', 'bridges': 'isla-bridges'}.get(name)
if binary:
    target = pathlib.Path(os.environ['CARGO_TARGET_DIR']) / 'release' / binary
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text('mock binary')
''')
        self.stub('nvim', '#!/bin/sh\necho "$@" >> "$HOME/nvim.log"\n')
        self.stub('fish', '#!/bin/sh\nexit 0\n')
        palette = self.cache / 'matugen/current-wallpaper'
        palette.parent.mkdir(parents=True)
        palette.symlink_to(self.home / 'existing.jpg')
        return dict(self.env, SHELL='/bin/bash')

    def test_full_sets_up_session_packages_and_services(self):
        env = self.prepare_full()
        result = self.run_install('--full', env=env)
        sudo = (self.home / 'sudo.log').read_text()
        self.assertIn('pacman -Syu --needed --noconfirm base-devel', sudo)
        self.assertIn('kitty nano firefox', sudo)
        self.assertIn('disable systemd-networkd.service', sudo)
        self.assertIn('enable NetworkManager.service', sudo)
        hypr = (self.config / 'hypr/hyprland.lua').read_text()
        self.assertIn('kb_layout = "es"', hypr)
        self.assertTrue(hypr.rstrip().endswith('pcall(require, "azog")'))
        self.assertIn('colors-kitty.conf', (self.config / 'kitty/kitty.conf').read_text())
        self.assertIn('symbol_map U+E900 Azog Mark', (self.config / 'kitty/kitty.conf').read_text())
        files_entry = (self.data / 'applications/azog-files.desktop').read_text()
        self.assertIn(f'Exec={REPO}/bar/scripts/azog-files %f', files_entry)
        self.assertIn('Name=Azog Settings', (self.data / 'applications/azog-settings.desktop').read_text())
        self.assertIn(f'Icon={REPO}/assets/brand/logo/azog-icon.svg', (self.data / 'applications/azog-settings.desktop').read_text())
        idle = (self.config / 'hypr/hypridle.conf').read_text()
        self.assertIn(f"lock_cmd = '{self.home}/.local/bin/azog-lock'", idle)
        self.assertIn('inhibit_sleep = 3', idle)
        for name in ('azog-mercury.jpg', 'azog-ink.png', 'azog-slate.png', 'azog-paper.png'):
            self.assertTrue((self.home / 'Wallpapers' / name).is_file(), name)
        self.assertFalse((self.home / 'Wallpapers/azog-mercury.svg').exists())
        self.assertEqual((self.home / '.zshrc').read_text(), (REPO / 'terminal/zsh/zshrc').read_text())
        self.assertEqual((self.data / 'fonts/azog').resolve(), REPO / 'assets/fonts')
        # The login screen starts the desktop, so no console autostart is written.
        self.assertFalse((self.home / '.bash_profile').exists())
        self.assertIn('enable --force sddm.service', sudo)
        self.assertIn('install -D -m644 -o sddm -g sddm', sudo)
        self.assertIn('install -m644', sudo)
        self.assertIn('the login screen appears', result.stdout)
        hypr_file = self.config / 'hypr/hyprland.lua'
        before = hypr_file.read_bytes()
        self.run_install('--session', '--skip-build', env=env)
        self.assertEqual(hypr_file.read_bytes(), before)

    def test_full_installs_terminal_profile_without_overwriting(self):
        env = self.prepare_full()
        own = self.config / 'starship.toml'
        own.parent.mkdir(parents=True, exist_ok=True)
        own.write_text('# mine\n')
        result = self.run_install('--full', env=env)
        self.assertEqual(own.read_text(), '# mine\n')
        self.assertIn('kept your own starship.toml', result.stdout)
        for name in ('fish/config.fish', 'fish/functions/fastfetch.fish', 'fastfetch/config.jsonc',
                     'starship/matugen.py', 'nvim/init.lua', 'nvim/lua/plugins/dashboard.lua'):
            self.assertEqual((self.config / name).read_bytes(), (REPO / 'terminal' / name).read_bytes(), name)
        self.assertIn('Lazy! restore', (self.home / 'nvim.log').read_text())
        self.assertIn('fish zsh zsh-autosuggestions zsh-syntax-highlighting zsh-history-substring-search zsh-completions starship fastfetch', (self.home / 'sudo.log').read_text())
        login_fish = pwd.getpwuid(os.getuid()).pw_shell.endswith('/fish')
        if not login_fish:
            self.assertIn('usermod --shell', (self.home / 'sudo.log').read_text())
        self.assertFalse((self.config / 'fish/conf.d/azog-autostart.fish').exists())
        self.run_install('--session', '--skip-build', env=dict(env, SHELL='/usr/bin/fish'))
        autostart = (self.config / 'fish/conf.d/azog-autostart.fish').read_text()
        self.assertIn('exec start-hyprland', autostart)
        (self.config / 'fish/config.fish').write_text('# edited\n')
        self.run_install('--session', '--skip-build', env=env)
        self.assertEqual((self.config / 'fish/config.fish').read_text(), '# edited\n')

    def test_session_keeps_user_hyprland_config(self):
        env = self.prepare_full()
        hypr = self.config / 'hypr/hyprland.lua'
        hypr.parent.mkdir(parents=True)
        hypr.write_text('hl.config({ general = { gaps_in = 3 } })')
        result = self.run_install('--session', '--skip-build', env=env)
        self.assertIn('both actions run', result.stdout)
        text = hypr.read_text()
        self.assertTrue(text.startswith('hl.config({ general = { gaps_in = 3 } })'))
        self.assertEqual(text.count('pcall(require, "azog")'), 1)
        backups = list((self.state / 'azog/backups').glob('*/hyprland.lua'))
        self.assertEqual(backups[0].read_text(), 'hl.config({ general = { gaps_in = 3 } })')
        self.run_install('--session', '--skip-build', env=env)
        self.assertEqual(hypr.read_text().count('pcall(require, "azog")'), 1)
        self.assertFalse((self.home / 'sudo.log').exists())

    def test_session_points_hyprland_conf_users_to_lua(self):
        env = self.prepare_full()
        conf = self.config / 'hypr/hyprland.conf'
        conf.parent.mkdir(parents=True)
        conf.write_text('monitor = , preferred, auto, 1\n')
        result = self.run_install('--session', '--skip-build', env=env)
        self.assertEqual(conf.read_text(), 'monitor = , preferred, auto, 1\n')
        self.assertIn('only reads hyprland.lua', result.stdout)

    def test_session_replaces_hyprland_generated_config(self):
        env = self.prepare_full()
        hypr = self.config / 'hypr/hyprland.lua'
        hypr.parent.mkdir(parents=True)
        hypr.write_text('-- AUTOGENERATED HYPRLAND CONFIG.\nhl.config({ autogenerated = true }) -- remove this line\n')
        result = self.run_install('--session', '--skip-build', env=env)
        text = hypr.read_text()
        self.assertNotIn('autogenerated', text)
        self.assertIn('Azog\'s own shortcuts', text)
        for key, mode in [('Print', 'region'), ('SHIFT + Print', 'screen')]:
            self.assertIn(f'hl.bind("{key}", hl.dsp.exec_cmd("qs -c azog ipc call azog screenshot {mode}")', text)
        self.assertIn('Wrote a starter Hyprland config', result.stdout)
        self.assertIn('log in at the text console', result.stdout)

    def test_session_replaces_hyprland_config_holding_only_azog(self):
        # An empty file or one with nothing but Azog's line has no settings; it gets the full starter.
        env = self.prepare_full()
        hypr = self.config / 'hypr/hyprland.lua'
        hypr.parent.mkdir(parents=True)
        only = '\n-- Azog: autostart, shortcuts and palette\npcall(require, "azog")\n'
        hypr.write_text(only)
        result = self.run_install('--session', '--skip-build', env=env)
        self.assertIn('Wrote a starter Hyprland config', result.stdout)
        self.assertIn("Azog's own shortcuts", hypr.read_text())
        self.run_install('--uninstall', env=env)
        self.assertEqual(hypr.read_text(), only)
        hypr.write_text('')
        self.run_install('--session', '--skip-build', env=env)
        self.assertIn("Azog's own shortcuts", hypr.read_text())

    def test_fish_login_has_no_manual_start_note(self):
        env = self.prepare_full()
        env['SHELL'] = '/usr/bin/fish'
        result = self.run_install('--session', '--skip-build', env=env)
        self.assertNotIn('Run start-hyprland', result.stdout)
        self.assertTrue((self.config / 'fish/conf.d/azog-autostart.fish').exists())

    def test_rerun_offers_no_reboot_when_nothing_needs_one(self):
        env = self.prepare_full()
        running = Path('/usr/lib/modules') / os.uname().release
        if not running.is_dir():
            self.skipTest('the running kernel has no modules directory here (container)')
        first = self.run_install('--full', env=env)
        self.assertIn('After the reboot', first.stdout)
        # Same machine, second run: the login screen, shell and network are already in place.
        self.stub('systemctl', '#!/bin/sh\n[ "$1" = is-enabled ] && [ "$3" != systemd-networkd.service ] && exit 0\n'
                  '[ "$1" = is-enabled ] && exit 1\nexit 0\n')
        again = self.run_install('--full', env=dict(env, SHELL='/usr/bin/fish'))
        self.assertIn('Nothing changed that needs a reboot', again.stdout)
        self.assertNotIn('After the reboot', again.stdout)
        self.assertNotIn('sudo reboot', again.stdout)

    def test_hardware_is_reported_before_the_confirmation(self):
        env = self.prepare_full()
        self.stub('lspci', '#!/bin/sh\necho "01:00.0 VGA compatible controller [0300]: NVIDIA Corporation TU116 [10de:2182]"\n')
        self.stub('systemd-detect-virt', '#!/bin/sh\necho kvm\n')
        self.stub('pacman', '#!/bin/sh\n[ "$1" = -Q ] && exit 1\nexit 0\n')
        result = self.run_install('--full', env=env)
        self.assertIn('NVIDIA GPU without the NVIDIA driver', result.stdout)
        self.assertIn('Virtual machine (kvm)', result.stdout)
        self.assertLess(result.stdout.index('NVIDIA GPU'), result.stdout.index('Azog is ready'))

    def fake_sys(self, *names):
        root = self.home / 'sys'
        for name in names:
            (root / name).mkdir(parents=True)
        return root

    def test_laptop_gets_lid_brightness_and_suspend(self):
        env = dict(self.prepare_full(), AZOG_SYSFS=str(self.fake_sys('class/power_supply/BAT0', 'class/backlight/intel_backlight')))
        self.run_install('--session', '--skip-build', env=env)
        hypr = (self.config / 'hypr/hyprland.lua').read_text()
        self.assertIn('switch:on:Lid Switch', hypr)
        self.assertIn('XF86MonBrightnessUp', hypr)
        for placeholder in ('@LID@', '@BRIGHTNESS@', '@KB_LAYOUT@'):
            self.assertNotIn(placeholder, hypr)
        idle = (self.config / 'hypr/hypridle.conf').read_text()
        self.assertIn('timeout = 300', idle)
        self.assertIn('systemctl suspend', idle)
        for placeholder in ('@SUSPEND@', '@LOCK_SEC@', '@OFF_SEC@', '@LOCK_MIN@', '@OFF_MIN@', '@LOCK@'):
            self.assertNotIn(placeholder, idle)

    def test_desktop_gets_no_lid_brightness_or_suspend(self):
        env = dict(self.prepare_full(), AZOG_SYSFS=str(self.fake_sys('class/power_supply/AC')))
        self.run_install('--session', '--skip-build', env=env)
        hypr = (self.config / 'hypr/hyprland.lua').read_text()
        self.assertNotIn('Lid Switch', hypr)
        self.assertNotIn('XF86MonBrightness', hypr)
        self.assertIn('pcall(require, "azog")', hypr)
        idle = (self.config / 'hypr/hypridle.conf').read_text()
        self.assertIn('timeout = 600', idle)
        self.assertNotIn('suspend', idle)

    def test_uninstall_removes_the_whole_session_but_keeps_edits(self):
        env = self.prepare_full()
        self.run_install('--full', env=env)
        self.run_install('--session', '--skip-build', env=env)  # adds the console autostart line to ~/.bash_profile
        profile = self.home / '.bash_profile'
        profile.write_text('export EDITOR=nano\n' + profile.read_text())
        (self.config / 'starship.toml').write_text('# edited\n')
        result = self.run_install('--uninstall', env=env)
        for path in ('hypr/hyprland.lua', 'hypr/hypridle.conf', 'kitty/kitty.conf', 'fish/config.fish',
                     'fastfetch/config.jsonc', 'nvim/init.lua'):
            self.assertFalse((self.config / path).exists(), path)
        for name in ('azog-mercury.jpg', 'azog-ink.png', 'azog-slate.png', 'azog-paper.png'):
            self.assertFalse((self.home / 'Wallpapers' / name).exists(), name)
        self.assertFalse((self.home / '.zshrc').exists())
        self.assertFalse((self.data / 'applications/azog-settings.desktop').exists())
        self.assertEqual((self.config / 'starship.toml').read_text(), '# edited\n')
        self.assertIn('Kept', result.stdout)
        self.assertEqual(profile.read_text(), 'export EDITOR=nano\n')
        self.assertIn('disable sddm.service', (self.home / 'sudo.log').read_text())
        self.assertFalse((self.state / 'azog/install-manifest.json').exists())

    def test_login_screen_failure_falls_back_to_console_autostart(self):
        env = self.prepare_full()
        self.stub('sudo', '#!/bin/sh\ncase "$*" in *themes/isla*) exit 1;; esac\necho "$@" >> "$HOME/sudo.log"\n')
        result = self.run_install('--full', env=env)
        self.assertIn('Login screen not installed', result.stdout)
        self.assertIn('exec start-hyprland', (self.home / '.bash_profile').read_text())
        self.assertIn('log in at the text console', result.stdout)

    def test_session_fails_before_changes_on_incomplete_checkout(self):
        env = self.prepare_full()
        missing = REPO / 'terminal/starship.toml'
        hidden = missing.with_name('starship.toml.hidden')
        missing.rename(hidden)
        try:
            result = self.run_install('--session', '--skip-build', env=env, success=False)
        finally:
            hidden.rename(missing)
        self.assertIn('Incomplete checkout, run git pull', result.stderr)
        self.assertFalse((self.config / 'hypr/hyprland.lua').exists())
        self.assertFalse((self.config / 'quickshell/azog').exists())

    def test_session_respects_profile_links_and_existing_require(self):
        env = self.prepare_full()
        profile = self.home / '.profile'
        profile.write_text('export EDITOR=nano\n')
        walls = self.home / 'Wallpapers'
        walls.symlink_to(self.home / 'elsewhere')
        hypr = self.config / 'hypr/hyprland.lua'
        hypr.parent.mkdir(parents=True)
        hypr.write_text("hl.config({})\nrequire 'azog'\n")
        result = self.run_install('--session', '--skip-build', env=env)
        self.assertFalse((self.home / '.bash_profile').exists())
        self.assertIn('exec start-hyprland', profile.read_text())
        self.assertTrue(profile.read_text().startswith('export EDITOR=nano\n'))
        self.assertEqual(hypr.read_text(), "hl.config({})\nrequire 'azog'\n")
        self.assertFalse((self.home / 'elsewhere').exists())
        self.assertIn('Wallpapers is a link', result.stdout)
        hypr.write_text('hl.config({})\n-- pcall(require, "azog")\n')
        self.run_install('--session', '--skip-build', env=env)
        self.assertTrue(hypr.read_text().endswith('\npcall(require, "azog")\n'))

    def test_zsh_profile_and_iwd_handover(self):
        env = dict(self.prepare_full(), SHELL='/usr/bin/zsh')
        self.stub('systemctl', '#!/bin/sh\n[ "$1" = is-enabled ] && [ "$3" = iwd.service ]\n')
        self.run_install('--session', '--services', '--skip-build', env=env)
        self.assertIn('exec start-hyprland', (self.home / '.zprofile').read_text())
        self.assertFalse((self.home / '.bash_profile').exists())
        sudo = (self.home / 'sudo.log').read_text().splitlines()
        self.assertIn('systemctl --quiet disable iwd.service', sudo)
        self.assertIn('systemctl --quiet enable NetworkManager.service', sudo)
        self.assertNotIn('--now NetworkManager', ' '.join(sudo))

    def test_help_and_missing_dependency(self):
        self.run_install('--help')
        (self.bin / 'qs').unlink()
        # A deliberately isolated PATH proves missing-command validation independent of host tools.
        env = dict(self.env, PATH=str(self.bin))
        result = subprocess.run([sys.executable, str(REPO / 'scripts/install.py'), '--skip-build'],
                                env=env, text=True, capture_output=True, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('qs', result.stderr)
        self.assertFalse((self.config / 'quickshell').exists())


if __name__ == '__main__':
    unittest.main()
