#!/usr/bin/env python3
"""Isolated transaction checks for the Matugen wallpaper pipeline."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest


SOURCE = Path(__file__).resolve().parents[1] / "matugen/.config/matugen/generate.py"


class PipelineTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.config = self.root / "config"
        self.cache = self.root / "cache" / "matugen"
        self.generator = self.config / "matugen/generate.py"
        self.generator.parent.mkdir(parents=True)
        shutil.copy2(SOURCE, self.generator)
        templates = self.generator.parent / "templates"
        templates.mkdir()
        (templates / "color.txt").write_text("{{ colors.primary.default.hex }}\n")
        (templates / "manifest.json").write_text(
            json.dumps([{"input": "color.txt", "output": "color.txt"}]))
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.wall = self.root / "wall paper.png"
        self.wall.write_bytes(b"fake image for mocked Matugen")
        self.other_wall = self.root / "other wall.png"
        self.other_wall.write_bytes(b"different fake image")
        (self.bin / "matugen").write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys, time, tomllib
args = sys.argv[1:]
mode = args[args.index('-m') + 1]
pathlib.Path(os.environ['MOCK_MODE_LOG']).write_text(mode)
config = pathlib.Path(args[args.index('-c') + 1])
if os.environ.get('MOCK_MATUGEN_FAIL') == '1': sys.exit(7)
time.sleep(float(os.environ.get('MOCK_DELAY', '0')))
data = tomllib.loads(config.read_text())
roles = 'surface background on_surface on_surface_variant primary on_primary primary_container on_primary_container secondary on_secondary secondary_container on_secondary_container tertiary on_tertiary tertiary_container on_tertiary_container error on_error error_container on_error_container outline outline_variant surface_container surface_container_low surface_container_high surface_container_highest surface_container_lowest'.split()
surfaces = {'surface', 'background', 'surface_container', 'surface_container_low', 'surface_container_high', 'surface_container_highest', 'surface_container_lowest'}
def tone(role, dark):
    if role == 'primary': return '#aabbcc' if dark else '#334455'
    if role in surfaces: return '#101010' if dark else '#fafafa'
    return '#f0f0f0' if dark else '#101010'
colors = {role: {'dark': {'color': tone(role, True)}, 'light': {'color': tone(role, False)}} for role in roles}
if os.environ.get('MOCK_RENDER_FAIL') == '1': del colors['primary']
base16 = {f'base{i:02x}': {'dark': {'color': '#123456'}, 'light': {'color': '#abcdef'}} for i in range(16)}
print(json.dumps({'colors': colors, 'base16': base16}))
''')
        (self.bin / "awww").write_text('''#!/usr/bin/env python3
import os, pathlib, sys
pathlib.Path(os.environ['MOCK_AWWW_LOG']).open('a').write(' '.join(sys.argv[1:]) + '\\n')
if os.environ.get('MOCK_POST_AWWW_CONFLICT') == '1':
    target = pathlib.Path(os.environ['XDG_CACHE_HOME']) / 'matugen/outputs/color.txt'
    target.unlink()
    target.write_text('foreign output')
sys.exit(9 if os.environ.get('MOCK_AWWW_FAIL') == '1' else 0)
''')
        for binary in ("matugen", "awww"):
            (self.bin / binary).chmod(0o755)
        for binary in ("fish", "hyprctl", "gsettings"):
            stub = self.bin / binary
            stub.write_text("#!/bin/sh\nexit 0\n")
            stub.chmod(0o755)
        (self.bin / "hyprctl").write_text("#!/bin/sh\nif [ \"$1\" = monitors ]; then printf '%s' \"${MOCK_MONITORS:-}\"; fi\n")
        (self.bin / "gsettings").write_text(
            "#!/bin/sh\n[ \"${MOCK_SETTINGS_FAIL:-0}\" = 0 ] || exit 1\n"
            "printf \"'%s'\\n\" \"${MOCK_COLOR_SCHEME:-prefer-dark}\"\n")
        pgrep = self.bin / "pgrep"
        pgrep.write_text("#!/bin/sh\ncase \" ${MOCK_RUNNING_NAMES:-} \" in *\" $2 \"*) exit 0;; *) exit 1;; esac\n")
        pgrep.chmod(0o755)
        for binary in ("swaync-client", "pkill"):
            stub = self.bin / binary
            stub.write_text("#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$MOCK_CLIENT_LOG\"\n")
            stub.chmod(0o755)
        quickshell = self.bin / "quickshell"
        quickshell.write_text("#!/bin/sh\n"
                              "if [ \"$3\" = list ]; then\n"
                              "  if [ \"${MOCK_QS_ABSENT:-}\" = 1 ]; then echo '[]'; else echo '[{\"id\":\"mock\"}]'; fi\n"
                              "  exit 0\nfi\n"
                              "printf '%s\\n' \"$*\" >> \"$MOCK_QS_LOG\"\n"
                              "[ \"$#\" -eq 6 ] || { echo 'Wrong IPC arity'; exit 1; }\n"
                              "[ \"${MOCK_QS_RELOAD_FAIL:-}\" != 1 ]\n")
        quickshell.chmod(0o755)
        self.env = os.environ.copy()
        self.env.update(XDG_CONFIG_HOME=str(self.config), XDG_CACHE_HOME=str(self.root / "cache"),
                        PATH=f"{self.bin}:{os.environ['PATH']}",
                        MOCK_AWWW_LOG=str(self.root / "awww.log"),
                        MOCK_MODE_LOG=str(self.root / "mode.log"),
                        MOCK_QS_LOG=str(self.root / "qs.log"),
                        MOCK_ROFI_LOG=str(self.root / "rofi.log"),
                        MOCK_CLIENT_LOG=str(self.root / "clients.log"))

    def run_generator(self, *args, env=None):
        return subprocess.run([sys.executable, str(self.generator), *map(str, args)],
                              env=env or self.env, text=True, capture_output=True)

    def test_seed_publishes_complete_palette_without_wallpaper_change(self):
        result = self.run_generator("--seed", self.wall)
        self.assertEqual(result.returncode, 0, result.stderr)
        palette = json.loads((self.cache / "palette.json").read_text())
        self.assertEqual((palette["version"], palette["generator"], palette["mode"]),
                         (1, "matugen", "dark"))
        self.assertEqual(palette["wallpaper"], str(self.wall))
        self.assertEqual(palette["colors"]["primary"], "#aabbcc")
        self.assertEqual(palette["colors"]["surface_container"], "#101010")
        self.assertEqual(palette["schemes"]["light"]["primary"], "#334455")
        self.assertEqual(len([k for k in palette["terminal"] if k.startswith("color")]), 16)
        self.assertEqual(palette["terminal"]["background"], "#101010")
        self.assertEqual(palette["terminal"]["foreground"], "#f0f0f0")
        self.assertEqual((self.cache / "outputs/color.txt").read_text(), "#aabbcc\n")
        self.assertFalse((self.root / "awww.log").exists())
        self.assertFalse((self.root / "rofi.log").exists())
        self.assertEqual((self.cache / "current-wallpaper").resolve(), self.wall)
        self.assertEqual((self.cache / "wallpaper.txt").read_text(), f"{self.wall}\n")
        self.assertEqual(os.readlink(self.cache / "wallpaper.txt"), "current/wallpaper.txt")

    def test_failed_generation_and_awww_preserve_previous_generation(self):
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        old = os.readlink(self.cache / "current")
        old_marker = (self.cache / "current-wallpaper").resolve()
        old_text = (self.cache / "wallpaper.txt").read_text()
        for flag in ("MOCK_MATUGEN_FAIL", "MOCK_RENDER_FAIL", "MOCK_AWWW_FAIL"):
            env = dict(self.env, **{flag: "1"})
            result = self.run_generator(self.other_wall, "--mode", "light", env=env)
            self.assertNotEqual(result.returncode, 0, flag)
            self.assertEqual(os.readlink(self.cache / "current"), old)
            self.assertEqual((self.cache / "palette.json").read_text(),
                             (self.cache / old / "palette.json").read_text())
            self.assertEqual((self.cache / "current-wallpaper").resolve(), old_marker)
            self.assertEqual((self.cache / "wallpaper.txt").read_text(), old_text)
            self.assertIn("gtk-application-prefer-dark-theme=1",
                          (self.config / "gtk-3.0/settings.ini").read_text())

    def test_refresh_and_light_mode_do_not_apply_wallpaper(self):
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        result = self.run_generator("--refresh", "--mode", "light")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads((self.cache / "palette.json").read_text())["colors"]["primary"],
                         "#334455")
        self.assertFalse((self.root / "awww.log").exists())

    def test_desktop_preference_selects_both_native_and_canonical_mode(self):
        for preference, expected in (("prefer-light", "light"),
                                     ("prefer-dark", "dark")):
            with self.subTest(preference=preference):
                result = self.run_generator("--seed", self.wall,
                                            env=dict(self.env, MOCK_COLOR_SCHEME=preference))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(json.loads((self.cache / "palette.json").read_text())["mode"], expected)
                self.assertEqual((self.root / "mode.log").read_text(), expected)
        for mode in ("dark", "light"):
            result = self.run_generator("--seed", self.wall, "--mode", mode)
            self.assertEqual(result.returncode, 0, result.stderr)
            result = self.run_generator("--refresh", env=dict(self.env, MOCK_COLOR_SCHEME="default"))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((self.root / "mode.log").read_text(), mode)
            self.assertEqual(json.loads((self.cache / "palette.json").read_text())["mode"], mode)
        result = self.run_generator("--refresh", env=dict(self.env, MOCK_SETTINGS_FAIL="1"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads((self.cache / "palette.json").read_text())["mode"], "light")

    def test_no_desktop_preference_first_seed_falls_back_to_dark(self):
        for settings in ({"MOCK_COLOR_SCHEME": "default"}, {"MOCK_SETTINGS_FAIL": "1"}):
            with self.subTest(settings=settings):
                shutil.rmtree(self.cache, ignore_errors=True)
                result = self.run_generator("--seed", self.wall, env=dict(self.env, **settings))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(json.loads((self.cache / "palette.json").read_text())["mode"], "dark")

    def test_gtk_preference_preserves_other_settings_and_permissions(self):
        settings = self.config / "gtk-3.0/settings.ini"
        settings.parent.mkdir()
        settings.write_text("# Personal settings\n[Settings]\ngtk-font-name=Custom 12\n"
                            "gtk-application-prefer-dark-theme=1\n[Other]\nvalue=keep\n")
        settings.chmod(0o640)
        for mode in ("light", "dark"):
            result = self.run_generator("--seed", self.wall, "--mode", mode)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(f"gtk-application-prefer-dark-theme={int(mode == 'dark')}", settings.read_text())
            self.assertIn("gtk-font-name=Custom 12", settings.read_text())
            self.assertIn("[Other]\nvalue=keep", settings.read_text())
            self.assertEqual(settings.stat().st_mode & 0o777, 0o640)
            self.assertIn(f"gtk-application-prefer-dark-theme={int(mode == 'dark')}",
                          (self.config / "gtk-4.0/settings.ini").read_text())

    def test_gtk_foreign_symlink_is_preserved_before_publication(self):
        foreign = self.root / "personal-settings.ini"
        foreign.write_text("[Settings]\ngtk-font-name=Keep 11\n")
        settings = self.config / "gtk-3.0/settings.ini"
        settings.parent.mkdir()
        settings.symlink_to(foreign)
        result = self.run_generator("--seed", self.wall)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertFalse((self.cache / "current").exists())
        self.assertIn("Refusing to replace linked GTK settings", result.stderr)
        self.assertTrue(settings.is_symlink())
        self.assertEqual(foreign.read_text(), "[Settings]\ngtk-font-name=Keep 11\n")
        settings.unlink()
        settings.parent.rmdir()
        shared = self.root / "shared-gtk"
        shared.mkdir()
        settings.parent.symlink_to(shared, target_is_directory=True)
        result = self.run_generator("--seed", self.wall)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertTrue(settings.parent.is_symlink())
        self.assertEqual(list(shared.iterdir()), [])

    def test_publish_failure_after_awww_reports_partial_apply(self):
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        old = os.readlink(self.cache / "current")
        result = self.run_generator(self.other_wall,
                                    env=dict(self.env, MOCK_POST_AWWW_CONFLICT="1"))
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("wallpaper changed but palette generation failed", result.stderr)
        self.assertEqual(os.readlink(self.cache / "current"), old)
        self.assertEqual((self.cache / "current-wallpaper").resolve(), self.wall)
        self.assertIn(str(self.other_wall), (self.root / "awww.log").read_text())

    def test_successful_apply_switches_wallpaper_and_palette(self):
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        result = self.run_generator(self.other_wall)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("ISLA_WALLPAPER_HANDOFF", result.stdout)
        self.assertEqual((self.cache / "current-wallpaper").resolve(), self.other_wall)
        self.assertEqual((self.cache / "wallpaper.txt").read_text(), f"{self.other_wall}\n")
        self.assertEqual(json.loads((self.cache / "palette.json").read_text())["wallpaper"],
                         str(self.other_wall))
        command = (self.root / "awww.log").read_text()
        self.assertIn("--transition-type grow --transition-pos top", command)
        self.assertIn("--transition-duration 1.45", command)
        self.assertIn("--transition-bezier 0.65,0,0.35,1 --transition-step 35 --transition-fps 144", command)
        self.assertEqual((self.root / "qs.log").read_text().splitlines(),
                         [f"-p {self.config}/quickshell/azog ipc call azog reloadColors"])
        self.assertNotIn("optional Isla reload failed", result.stderr)
        self.assertFalse((self.root / "rofi.log").exists())
        self.assertFalse((self.root / "clients.log").exists())

    def test_a_monitor_can_keep_its_own_wallpaper(self):
        monitors = json.dumps([{"name": "DP-1", "refreshRate": 60}, {"name": "HDMI-A-1", "refreshRate": 60}])
        env = dict(self.env, MOCK_MONITORS=monitors)
        self.assertEqual(self.run_generator("--seed", self.wall, env=env).returncode, 0)
        palette = (self.cache / "palette.json").read_text()
        awww = self.root / "awww.log"

        result = self.run_generator("--output", "HDMI-A-1", self.other_wall, env=env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(awww.read_text().startswith(f"img {self.other_wall} --outputs HDMI-A-1 --transition-type grow"))
        self.assertEqual((self.cache / "palette.json").read_text(), palette)  # the palette follows the shared one
        self.assertEqual(json.loads((self.cache / "monitor-wallpapers.json").read_text()),
                         {"HDMI-A-1": str(self.other_wall)})

        awww.unlink()
        self.assertEqual(self.run_generator(self.wall, env=env).returncode, 0)
        self.assertTrue(awww.read_text().startswith(f"img {self.wall} --outputs DP-1 "))

        awww.unlink()
        self.assertEqual(self.run_generator("--restore", env=env).returncode, 0)
        self.assertEqual(awww.read_text().splitlines(), [
            f"img {self.wall} --outputs DP-1 --transition-type none",
            f"img {self.other_wall} --outputs HDMI-A-1 --transition-type none"])

        awww.unlink()
        self.assertEqual(self.run_generator("--clear-output", "HDMI-A-1", env=env).returncode, 0)
        self.assertTrue(awww.read_text().startswith(f"img {self.wall} --outputs HDMI-A-1 "))
        self.assertEqual(json.loads((self.cache / "monitor-wallpapers.json").read_text()), {})
        awww.unlink()
        self.assertEqual(self.run_generator(self.other_wall, env=env).returncode, 0)
        self.assertNotIn("--outputs", awww.read_text())

    def test_wallpaper_change_runs_the_user_hook_but_a_seed_does_not(self):
        hook_log = self.root / "hooks.log"
        hook = self.bin / "azog-hook"
        hook.write_text(f"#!/bin/sh\nprintf '%s\\n' \"$*\" >> '{hook_log}'\n")
        hook.chmod(0o755)
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        self.assertFalse(hook_log.exists())
        result = self.run_generator(self.other_wall)
        self.assertEqual(result.returncode, 0, result.stderr)
        # Still the dynamic theme: only the wallpaper event fires.
        self.assertEqual(hook_log.read_text().splitlines(), [f"wallpaper-set {self.other_wall}"])

    def test_transition_origin_from_cli_and_environment(self):
        for args, env, expected in [
            (("--transition-origin", "0.25,0.75"), self.env, "0.25,0.25"),
            ((), dict(self.env, ISLA_WALLPAPER_ORIGIN="1,0"), "1.0,1.0"),
            (("--transition-origin", "0,1"), dict(self.env, ISLA_WALLPAPER_ORIGIN="bad"), "0.0,0.0"),
        ]:
            with self.subTest(expected=expected):
                result = self.run_generator(self.wall, *args, env=env)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"--transition-pos {expected}", (self.root / "awww.log").read_text().splitlines()[-1])
        for origin in ("bad", "nan,0", "inf,0", "0,-1", "1.1,0", "0,0,0"):
            result = self.run_generator(self.wall, "--transition-origin", origin)
            self.assertEqual(result.returncode, 2, result.stderr)

    def test_failed_awww_never_emits_handoff(self):
        result = self.run_generator(self.wall, "--isla-feedback", env=dict(self.env, MOCK_AWWW_FAIL="1"))
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertNotIn("ISLA_WALLPAPER_HANDOFF", result.stdout)

    def test_transition_matches_monitor_refresh_with_bounded_cost(self):
        for rate, expected in [(59.94, 60), (239.964, 240), (360, 240)]:
            with self.subTest(rate=rate):
                result = self.run_generator(self.wall, env=dict(self.env, MOCK_MONITORS=json.dumps([
                    {"refreshRate": rate, "disabled": False}])))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"--transition-fps {expected}", (self.root / "awww.log").read_text().splitlines()[-1])

    def test_reduced_motion_avoids_spatial_transition(self):
        result = self.run_generator(self.wall, "--reduce-motion")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--transition-type none", (self.root / "awww.log").read_text())

    def test_isla_feedback_handoff_follows_awww_and_holds_confirmation(self):
        process = subprocess.Popen([sys.executable, str(self.generator), "--isla-feedback", str(self.wall)],
                                   env=self.env, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            self.assertEqual(process.stdout.readline(), "ISLA_WALLPAPER_HANDOFF\n")
            self.assertTrue((self.root / "awww.log").exists(), "handoff follows successful awww submission")
            handoff = time.monotonic()
            output, error = process.communicate(timeout=5)
            self.assertEqual(process.returncode, 0, error)
            self.assertGreaterEqual(time.monotonic() - handoff, 1.4)
            self.assertIn("matugen: published", output)
            self.assertTrue((self.root / "awww.log").exists())
        finally:
            if process.poll() is None:
                process.kill()
                process.communicate()

    def test_isla_feedback_only_announces_prepared_apply(self):
        self.assertEqual(self.run_generator("--seed", self.wall, "--isla-feedback").returncode, 0)
        self.assertNotIn("ISLA_WALLPAPER_HANDOFF", self.run_generator("--refresh", "--isla-feedback").stdout)
        self.assertFalse((self.root / "awww.log").exists())
        for flag in ("MOCK_MATUGEN_FAIL", "MOCK_RENDER_FAIL"):
            with self.subTest(flag=flag):
                result = self.run_generator(self.other_wall, "--isla-feedback", env=dict(self.env, **{flag: "1"}))
                self.assertNotEqual(result.returncode, 0)
                self.assertNotIn("ISLA_WALLPAPER_HANDOFF", result.stdout)
        (self.cache / "outputs/color.txt").unlink()
        (self.cache / "outputs/color.txt").write_text("foreign output")
        result = self.run_generator(self.other_wall, "--isla-feedback")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("ISLA_WALLPAPER_HANDOFF", result.stdout)
        self.assertFalse((self.root / "awww.log").exists())

    def test_isla_feedback_does_not_announce_missing_awww(self):
        preflight_bin = self.root / "preflight-bin"
        preflight_bin.mkdir()
        (preflight_bin / "matugen").symlink_to(self.bin / "matugen")
        (preflight_bin / "python3").symlink_to(sys.executable)
        result = self.run_generator(self.wall, "--isla-feedback",
                                    env=dict(self.env, PATH=str(preflight_bin)))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("awww executable is unavailable", result.stderr)
        self.assertNotIn("ISLA_WALLPAPER_HANDOFF", result.stdout)
        self.assertFalse((self.root / "awww.log").exists())

    def test_reduced_motion_feedback_has_no_close_delay(self):
        start = time.monotonic()
        result = self.run_generator(self.wall, "--reduce-motion", "--isla-feedback")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[0], "ISLA_WALLPAPER_HANDOFF")
        self.assertLess(time.monotonic() - start, 0.42)
        self.assertIn("--transition-type none", (self.root / "awww.log").read_text())

    def test_absent_shell_does_not_make_apply_fail(self):
        result = self.run_generator(self.wall, env=dict(self.env, MOCK_QS_ABSENT="1"))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.root / "qs.log").exists())

    def test_running_shell_reload_failure_reports_partial_apply(self):
        result = self.run_generator(self.wall, env=dict(self.env, MOCK_QS_RELOAD_FAIL="1"))
        self.assertEqual(result.returncode, 3, result.stderr)
        self.assertIn("palette published but live reload failed", result.stderr)
        self.assertEqual((self.cache / "current-wallpaper").resolve(), self.wall)

    def test_only_running_optional_clients_are_reloaded(self):
        env = dict(self.env, MOCK_RUNNING_NAMES="swaync kitty")
        result = self.run_generator("--refresh", env=env)
        self.assertNotEqual(result.returncode, 0)  # No prior current wallpaper.
        self.assertFalse((self.root / "clients.log").exists())
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        result = self.run_generator("--refresh", env=env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "clients.log").read_text().splitlines(),
                         ["-USR1 -x kitty"])

    @unittest.skipUnless(shutil.which("fish"), "Real Fish required for universal notification")
    def test_fish_notification_is_visible_to_other_shells(self):
        fish = shutil.which("fish")
        (self.bin / "fish").unlink()
        (self.bin / "fish").symlink_to(fish)
        self.assertEqual(self.run_generator("--seed", self.wall).returncode, 0)
        result = self.run_generator("--refresh")
        self.assertEqual(result.returncode, 0, result.stderr)
        probe = subprocess.run([fish, "-c", "set -qU matugen_sync_signal"],
                               env=self.env, capture_output=True, text=True)
        self.assertEqual(probe.returncode, 0, "Matugen did not publish a persistent Fish notification")

    def test_concurrent_seeds_publish_whole_generation(self):
        env = dict(self.env, MOCK_DELAY="0.2")
        command = [sys.executable, str(self.generator), "--seed", str(self.wall)]
        first = subprocess.Popen(command, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        second = subprocess.Popen(command, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        for process in (first, second):
            _, error = process.communicate(timeout=10)
            self.assertEqual(process.returncode, 0, error)
        self.assertEqual((self.cache / "outputs/color.txt").read_text(), "#aabbcc\n")
        self.assertEqual(len(list((self.cache / "generations").iterdir())), 2)

    @unittest.skipUnless((Path.home() / ".local/bin/matugen").is_file() and shutil.which("magick"),
                         "Real Matugen and ImageMagick are required for native template smoke")
    def test_real_kitty_template_matches_canonical_terminal(self):
        real_matugen = Path.home() / ".local/bin/matugen"
        image = self.root / "real image.png"
        subprocess.run(["magick", "-size", "3x3", "xc:#b06060", str(image)], check=True)
        env = dict(self.env, PATH=f"{real_matugen.parent}:{os.environ['PATH']}")
        result = subprocess.run([sys.executable, str(SOURCE), "--seed", str(image)],
                                env=env, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        palette = json.loads((self.cache / "palette.json").read_text())
        kitty = dict(line.split(maxsplit=1) for line in
                     (self.cache / "outputs/colors-kitty.conf").read_text().splitlines()
                     if line and not line.startswith("#"))
        self.assertEqual(palette["terminal"]["background"], kitty["background"])
        self.assertEqual(palette["terminal"]["foreground"], kitty["foreground"])
        self.assertEqual(palette["terminal"]["color0"], kitty["color0"])
        self.assertEqual(palette["terminal"]["color7"], kitty["color7"])

    @unittest.skipUnless((Path.home() / ".local/bin/matugen").is_file() and shutil.which("magick"),
                         "Real Matugen and ImageMagick are required for contrast checks")
    def test_hostile_wallpapers_keep_text_readable_in_every_output(self):
        real_matugen = Path.home() / ".local/bin/matugen"
        env = dict(self.env, PATH=f"{real_matugen.parent}:{os.environ['PATH']}")
        sys.path.insert(0, str(SOURCE.parent))
        import generate
        for name, fill in (("red", "#ff0000"), ("blood", "#5a0000"), ("neon", "#00ff40"),
                           ("yellow", "#ffee00"), ("white", "#ffffff"), ("black", "#000000")):
            image = self.root / f"{name}.png"
            subprocess.run(["magick", "-size", "8x8", f"xc:{fill}", str(image)], check=True)
            for mode in ("dark", "light"):
                result = subprocess.run([sys.executable, str(SOURCE), "--seed", "--mode", mode, str(image)],
                                        env=env, text=True, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                palette = json.loads((self.cache / "palette.json").read_text())
                term, colors = palette["terminal"], palette["colors"]
                label = f"{name}/{mode}"
                self.assertGreaterEqual(generate.contrast(term["foreground"], term["background"]), 7, label)
                self.assertGreaterEqual(generate.contrast(term["color8"], term["background"]), 4.5, label)
                for index in (1, 2, 3, 4, 5, 6):
                    self.assertGreaterEqual(generate.contrast(term[f"color{index}"], term["background"]), 4.5, label)
                for role in ("on_surface_variant", "primary", "secondary", "tertiary", "error"):
                    self.assertGreaterEqual(generate.contrast(colors[role], colors["surface"]), 4.5, f"{label} {role}")
                kitty = dict(line.split(maxsplit=1) for line in
                             (self.cache / "outputs/colors-kitty.conf").read_text().splitlines()
                             if line and not line.startswith("#"))
                self.assertEqual(kitty["foreground"], term["foreground"], label)
                self.assertEqual(kitty["color8"], term["color8"], label)


if __name__ == "__main__":
    unittest.main()
