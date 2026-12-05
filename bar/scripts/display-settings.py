#!/usr/bin/env python3
"""JSON-lines display preview bridge. Only this module talks to Hyprland."""
import json
import fcntl
import math
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile
import time

FILE = Path(os.environ.get('AZOG_MONITORS_CONFIG') or Path(os.environ.get('XDG_CONFIG_HOME') or Path.home() / '.config') / 'azog/monitors.json')
FIELDS = {'disabled', 'mode', 'scale', 'transform', 'vrr', 'x', 'y', 'mirror'}
TIMEOUT = 15
RANGES = {'transform': (0, 7), 'vrr': (-1, 3), 'x': (-65536, 65536), 'y': (-65536, 65536)}
LOCK = Path(os.environ.get('XDG_RUNTIME_DIR') or tempfile.gettempdir()) / ('azog-monitors-' + str(os.getuid()) + '.lock')


def lock():
    stream = open(LOCK, 'a')
    try:
        fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        stream.close()
        raise RuntimeError('Another display preview is active')
    return stream


def run(*args):
    result = subprocess.run([os.environ.get('AZOG_HYPRCTL', 'hyprctl'), *args], capture_output=True, text=True, timeout=3)
    text = result.stdout.strip()
    if result.returncode or not text or (args[0] == 'eval' and text != 'ok'):
        raise RuntimeError((result.stderr or text or 'hyprctl failed').strip()[:300])
    return text


def query():
    monitors = json.loads(run('-j', 'monitors', 'all'))
    if not isinstance(monitors, list):
        raise ValueError('Invalid monitor response')
    for item in monitors:
        if not isinstance(item, dict) or not isinstance(item.get('name'), str):
            raise ValueError('Invalid monitor response')
        item['mode'] = (str(item.get('width', 0)) + 'x' + str(item.get('height', 0)) + '@' + str(item.get('refreshRate', 0))) if item.get('width') else 'preferred'
        current_rate = item.get('refreshRate', 0)
        for mode in item.get('availableModes', []):
            match = re.fullmatch(r'(\d+)x(\d+)@(\d+(?:\.\d+)?)(?:Hz)?', mode)
            if match and int(match[1]) == item.get('width') and int(match[2]) == item.get('height') and abs(float(match[3]) - current_rate) < .02:
                item['mode'] = mode
                break
        item['mirror'] = '' if item.get('mirrorOf', 'none') == 'none' else item['mirrorOf']
        # hyprctl exposes active VRR, not the configured fullscreen-only policy.
        item['vrrMode'] = int(bool(item.get('vrr', False)))
    return monitors


def values(item):
    return {key: item.get(key, default) for key, default in
            [('mirror', ''), ('disabled', False), ('mode', 'preferred'), ('scale', 1), ('transform', 0), ('x', 0), ('y', 0)]} | {'vrr': item.get('vrrMode', 0)}


def validate(patch, monitor=None):
    if not isinstance(patch, dict) or not patch or not set(patch) <= FIELDS:
        raise ValueError('Invalid display fields')
    for key, value in patch.items():
        if key == 'mirror' and not isinstance(value, str):
            raise ValueError('Invalid mirror output')
        if key == 'disabled' and type(value) is not bool:
            raise ValueError('Invalid disabled value')
        if key == 'scale' and (type(value) not in (int, float) or not math.isfinite(value) or not 0.25 <= value <= 4):
            raise ValueError('Scale must be between 0.25 and 4')
        if key in RANGES and (type(value) is not int or not RANGES[key][0] <= value <= RANGES[key][1]):
            raise ValueError('Invalid ' + key)
        if key == 'mode':
            if not isinstance(value, str) or not (value == 'preferred' or re.fullmatch(r'[1-9]\d*x[1-9]\d*@\d+(?:\.\d+)?(?:Hz)?', value)):
                raise ValueError('Invalid display mode')
            if monitor and value != 'preferred' and value.removesuffix('Hz') not in {mode.removesuffix('Hz') for mode in monitor.get('availableModes', [])}:
                raise ValueError('Display mode is not available')
    return patch


def validate_mirrors(targets, connected=True):
    for name, target in targets.items():
        source = target.get('mirror', '')
        if source == name:
            raise ValueError('A display cannot mirror itself')
        if source and connected and not target.get('disabled', False):
            if source not in targets or targets[source].get('disabled', False):
                raise ValueError('Mirror source must be connected and active; remove its mirrors before disabling it')
        seen = {name}
        while source in targets:
            if source in seen:
                raise ValueError('Display mirror cycle is not allowed')
            seen.add(source)
            source = targets[source].get('mirror', '')


def mirror_depth(name, targets):
    depth = 0
    while targets.get(name, {}).get('mirror') in targets:
        name = targets[name]['mirror']
        depth += 1
    return depth


def apply(name, patch):
    validate(patch)
    fields = ['output = ' + json.dumps(name)]
    for key, value in patch.items():
        if key in ('x', 'y'):
            continue
        fields.append(key + ' = ' + json.dumps(value))
    if 'x' in patch or 'y' in patch:
        fields.append('position = ' + json.dumps(str(patch['x']) + 'x' + str(patch['y'])))
    run('eval', 'hl.monitor({ ' + ', '.join(fields) + ' })')


def restore(baseline):
    current = {item['name']: item for item in query()}
    baseline = {name: dict(patch) for name, patch in baseline.items() if name in current}
    for name, patch in baseline.items():
        if 'x' in patch or 'y' in patch:
            baseline[name] = {'x': current[name].get('x', 0), 'y': current[name].get('y', 0)} | patch
    targets = {name: values(item) | baseline.get(name, {}) for name, item in current.items()}
    if targets and all(target['disabled'] for target in targets.values()):
        name = next(iter(targets))
        targets[name]['disabled'] = False
        baseline.setdefault(name, {})['disabled'] = False
    for name, target in targets.items():
        source = target['mirror']
        if source and (source not in targets or targets[source]['disabled']):
            target['mirror'] = ''
            baseline.setdefault(name, {})['mirror'] = ''
    validate_mirrors(targets)
    # Sources are enabled before their mirrors; disabled outputs go last.
    ordered = sorted(baseline.items(), key=lambda pair: (targets[pair[0]]['disabled'], mirror_depth(pair[0], targets)))
    failures = []
    for name, target in ordered:
        if 'mirror' in target and current[name]['mirror'] and current[name]['mirror'] != target['mirror']:
            try:
                apply(name, {'mirror': ''})
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                failures.append(str(error))
    for name, target in ordered:
        if name in current:
            try:
                apply(name, target)
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                failures.append(str(error))
    if failures:
        raise RuntimeError('Rollback failed: ' + '; '.join(failures))


def read_saved():
    try:
        data = json.loads(FILE.read_text())
    except FileNotFoundError:
        return {'version': 1, 'monitors': {}}
    if not isinstance(data, dict) or data.get('version') != 1 or not isinstance(data.get('monitors'), dict):
        raise ValueError('Invalid saved monitor settings')
    if 'primary' in data and (not isinstance(data['primary'], str) or not data['primary']):
        raise ValueError('Invalid saved primary output')
    for name, patch in data['monitors'].items():
        if not isinstance(name, str) or not name:
            raise ValueError('Invalid saved output')
        validate(patch)
    validate_mirrors(data['monitors'], connected=False)
    return data


def persist(settings):
    FILE.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix='.monitors-', dir=FILE.parent)
    try:
        with os.fdopen(fd, 'w') as stream:
            json.dump(settings, stream, indent=2)
            stream.write('\n')
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, FILE)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def resolve_primary(monitors, saved):
    active = [item['name'] for item in monitors if not item.get('disabled', False)]
    return saved if saved in active else next((name for name in active if not name.startswith(('eDP', 'LVDS', 'DSI'))), active[0] if active else '')


def restore_primary(name, focus=False):
    if not name:
        return
    # Reuse one rule per output across hotplug restores; only one is enabled.
    run('eval', 'azog_primary_rules = azog_primary_rules or {}; '
        'local name = ' + json.dumps(name) + '; '
        'if not azog_primary_rules[name] then '
        'azog_primary_rules[name] = hl.workspace_rule({ workspace = "1", monitor = name, default = true }) end; '
        'for output, rule in pairs(azog_primary_rules) do rule:set_enabled(output == name) end')
    if focus:
        run('eval', 'hl.dispatch(hl.dsp.focus({ monitor = ' + json.dumps(name) + ' }))')


def startup(focus=False):
    try:
        held_lock = lock()
    except RuntimeError:
        return
    settings = read_saved()
    saved = settings['monitors']
    monitors = query()
    targets = {item['name']: dict(saved.get(item['name'], {})) for item in monitors}
    external = any(not item['name'].startswith('eDP') and not targets[item['name']].get('disabled', item.get('disabled', False)) for item in monitors)
    mirror_sources = {targets[item['name']].get('mirror', item.get('mirror', '')) for item in monitors
                      if not targets[item['name']].get('disabled', item.get('disabled', False))}
    for item in monitors:
        if item['name'].startswith('eDP') and 'disabled' not in targets[item['name']]:
            targets[item['name']]['disabled'] = external and item['name'] not in mirror_sources
    if monitors and all(targets[item['name']].get('disabled', item.get('disabled', False)) for item in monitors):
        targets[monitors[0]['name']]['disabled'] = False
    restore({item['name']: targets[item['name']] for item in monitors
             if any(values(item).get(key) != value for key, value in targets[item['name']].items())})
    restore_primary(resolve_primary(query(), settings.get('primary')), focus)


def guard(baseline):
    deadline = time.monotonic() + TIMEOUT
    touched = {}
    buffer = b''
    while time.monotonic() < deadline:
        ready, _, _ = select.select([sys.stdin], [], [], max(0, deadline - time.monotonic()))
        if not ready:
            break
        data = os.read(sys.stdin.fileno(), 65536)
        if not data:
            break
        buffer += data
        while b'\n' in buffer:
            line, buffer = buffer.split(b'\n', 1)
            if line == b'keep':
                print('kept')
                return
            command = json.loads(line)
            for name, fields in command['touch'].items():
                touched.setdefault(name, {}).update({field: baseline[name][field] for field in fields})
    restore(touched)
    print('restored')


class Bridge:
    def __init__(self):
        self.monitors = []
        self.primary = ''
        self.baseline = None
        self.pending = {}
        self.touched = {}
        self.watchdog = None
        self.deadline = 0
        self.error = ''
        self.available = False
        self.held_lock = None

    def refresh(self):
        self.monitors = query()
        self.primary = resolve_primary(self.monitors, read_saved().get('primary'))
        self.available = True
        for item in self.monitors:
            if item['name'] in self.pending:
                item['vrrMode'] = self.pending[item['name']].get('vrr', item['vrrMode'])

    def emit(self, ok=True):
        print(json.dumps({'ok': ok, 'available': self.available, 'monitors': self.monitors, 'primary': self.primary, 'dirty': self.baseline is not None,
                          'remaining': max(0, math.ceil(self.deadline - time.monotonic())) if self.baseline is not None else 0, 'error': self.error}), flush=True)

    def finish_guard(self, keep=False):
        if not self.watchdog:
            return
        output, error = self.watchdog.communicate('keep\n' if keep else '', timeout=12)
        failed = self.watchdog.returncode
        self.watchdog = None
        if self.held_lock:
            self.held_lock.close()
            self.held_lock = None
        if failed:
            raise RuntimeError(error.strip() or output.strip() or 'Display rollback failed')
        if keep and output.strip() != 'kept':
            raise RuntimeError('Display preview expired before confirmation')

    def discard(self):
        if self.watchdog:
            self.finish_guard()
        elif self.baseline:
            restore(self.touched)
        self.baseline = None
        self.pending = {}
        self.touched = {}
        self.refresh()

    def command(self, command):
        action = command.get('action')
        if action == 'refresh':
            self.refresh()
        elif action == 'setPrimary':
            self.refresh()
            name = command.get('name')
            if not any(item['name'] == name and not item.get('disabled', False) for item in self.monitors):
                raise ValueError('Primary display must be connected and active')
            saved = read_saved()
            saved['primary'] = name
            persist(saved)
            self.primary = name
        elif action == 'discard':
            self.discard()
        elif action == 'save':
            if self.baseline is None:
                return
            if time.monotonic() >= self.deadline:
                self.discard()
                raise ValueError('Display preview expired')
            saved = read_saved()
            for name, patch in self.pending.items():
                saved['monitors'][name] = saved['monitors'].get(name, {}) | patch
            validate_mirrors(saved['monitors'], connected=False)
            self.finish_guard(keep=True)
            try:
                persist(saved)
            except Exception:
                restore(self.touched)
                self.baseline = None
                self.pending = {}
                raise
            self.baseline = None
            self.pending = {}
            self.touched = {}
            self.refresh()
        elif action == 'update':
            self.refresh()
            name = command.get('name')
            monitor = next((item for item in self.monitors if item['name'] == name), None)
            if monitor is None:
                raise ValueError('Display is no longer connected')
            patch = validate(command.get('patch'), monitor)
            target = values(monitor) | patch
            if target['disabled'] and not any(item['name'] != name and not item.get('disabled', False) for item in self.monitors):
                raise ValueError('Cannot disable the last active display')
            targets = {item['name']: values(item) for item in self.monitors}
            targets[name] = target
            if patch.get('mirror') and (patch['mirror'] not in targets or targets[patch['mirror']]['disabled']):
                raise ValueError('Mirror source must be connected and active')
            validate_mirrors(targets)
            if self.baseline is None:
                self.held_lock = lock()
                self.baseline = {item['name']: values(item) for item in self.monitors}
                self.deadline = time.monotonic() + TIMEOUT
                self.watchdog = subprocess.Popen([sys.executable, __file__, 'guard', json.dumps(self.baseline)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, start_new_session=True, pass_fds=(self.held_lock.fileno(),))
            if name not in self.baseline:
                raise ValueError('Confirm or discard changes before editing a newly connected display')
            if time.monotonic() >= self.deadline:
                self.discard()
                raise ValueError('Display preview expired')
            try:
                fields = set(patch)
                if 'x' in fields or 'y' in fields:
                    fields.update(('x', 'y'))
                self.touched.setdefault(name, {}).update({key: self.baseline[name][key] for key in fields})
                self.watchdog.stdin.write(json.dumps({'touch': {name: list(fields)}}) + '\n')
                self.watchdog.stdin.flush()
                apply(name, {key: target[key] for key in fields})
                self.pending[name] = self.pending.get(name, {}) | patch
                self.refresh()
            except Exception:
                self.discard()
                raise
        else:
            raise ValueError('Unknown display action')


def main():
    if len(sys.argv) > 1 and sys.argv[1] == 'guard':
        guard(json.loads(sys.argv[2]))
        return
    if len(sys.argv) > 1 and sys.argv[1] == 'restore':
        startup(focus="--focus" in sys.argv[2:])
        return
    bridge = Bridge()
    buffer = b''
    try:
        try:
            bridge.refresh()
        except Exception as error:
            bridge.error = str(error)
        bridge.emit(not bridge.error)
        while True:
            ready, _, _ = select.select([sys.stdin], [], [], 1)
            if bridge.baseline is not None and (time.monotonic() >= bridge.deadline or bridge.watchdog is None or bridge.watchdog.poll() is not None):
                try:
                    bridge.discard()
                    bridge.error = 'Display changes reverted'
                except Exception as error:
                    bridge.error = str(error)
                bridge.emit(False)
            if ready:
                data = os.read(sys.stdin.fileno(), 65536)
                if not data:
                    break
                buffer += data
                while b'\n' in buffer:
                    line, buffer = buffer.split(b'\n', 1)
                    bridge.error = ''
                    try:
                        command = json.loads(line)
                        if not isinstance(command, dict):
                            raise ValueError('Invalid display command')
                        bridge.command(command)
                    except Exception as error:
                        bridge.error = str(error)
                    bridge.emit(not bridge.error)
            elif bridge.baseline is not None:
                bridge.emit()
    finally:
        bridge.finish_guard()


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
