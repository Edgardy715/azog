#!/usr/bin/env python3
"""Isolated monitor bridge tests; never contacts a real compositor."""
import importlib.util
import json
import os
from pathlib import Path
import select
import subprocess
import tempfile
import time
from unittest.mock import patch

HELPER = Path(__file__).resolve().parents[1] / 'scripts/display-settings.py'
FAKE = '''#!/usr/bin/env python3
import json, os, re, sys
from pathlib import Path
p = Path(os.environ['FAKE_STATE'])
s = json.loads(p.read_text())
a = sys.argv[1:]
if a == ['-j', 'monitors', 'all']:
    print(json.dumps(s['monitors']))
elif a[0] == 'eval':
    if s.get('reject'): print('rejected'); sys.exit(1)
    code = a[1]
    if 'hl.monitor(' not in code:
        assert 'hl.workspace_rule({ workspace = "1", monitor = name, default = true })' in code or code.startswith('hl.dispatch(hl.dsp.focus({ monitor = ')
        s.setdefault('calls', []).append(code)
        p.write_text(json.dumps(s)); print('ok'); sys.exit(0)
    pairs = re.findall(r'(output|disabled|mode|scale|transform|vrr|position|mirror) = ("[^"]*"|true|false|-?[0-9.]+)', code)
    d = {k: json.loads(v) for k,v in pairs}
    name = d.pop('output')
    m = next(m for m in s['monitors'] if m['name'] == name)
    if 'position' in d:
        m['x'],m['y'] = map(int, d.pop('position').split('x'))
    if 'mode' in d:
        mode = d.pop('mode').removesuffix('Hz')
        if mode != 'preferred':
            size, rate = mode.split('@'); m['width'],m['height'] = map(int,size.split('x')); m['refreshRate'] = float(rate)
    if 'mirror' in d:
        m['mirrorOf'] = d.pop('mirror') or 'none'
    m.update(d)
    for output in s['monitors']:
        source = output.get('mirrorOf', 'none')
        if not output['disabled'] and source != 'none':
            origin = next(item for item in s['monitors'] if item['name'] == source)
            assert not origin['disabled'], 'inactive mirror source'
        seen = {output['name']}
        while source != 'none':
            assert source not in seen, 'transient mirror cycle'
            seen.add(source)
            source = next(item for item in s['monitors'] if item['name'] == source).get('mirrorOf', 'none')
    s.setdefault('calls', []).append(code)
    p.write_text(json.dumps(s)); print('ok')
else: sys.exit(2)
'''


def monitor(name, disabled=False):
    return dict(name=name, description=name, width=1920, height=1080, refreshRate=59.94006,
                disabled=disabled, scale=1, transform=0, x=0 if name == 'eDP-1' else 1920, y=0, vrr=False,
                availableModes=['1920x1080@59.94006Hz', '1280x720@60.00Hz'])


with tempfile.TemporaryDirectory(prefix='azog-displays-test-') as temporary:
    folder = Path(temporary)
    fake = folder / 'hyprctl'
    fake.write_text(FAKE); fake.chmod(0o755)
    state = folder / 'state.json'
    state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1', True)]}))
    config = folder / 'config/monitors.json'
    env = dict(os.environ, AZOG_HYPRCTL=str(fake), AZOG_MONITORS_CONFIG=str(config), FAKE_STATE=str(state), XDG_RUNTIME_DIR=str(folder))
    spec = importlib.util.spec_from_file_location('display_bridge', HELPER)
    module = importlib.util.module_from_spec(spec)
    with patch.dict(os.environ, env):
        spec.loader.exec_module(module)

    process = subprocess.Popen(['python3', '-u', str(HELPER), 'bridge'], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

    def read_until(predicate=lambda response: True, timeout=5):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            if select.select([process.stdout], [], [], max(0, end-time.monotonic()))[0]:
                response = json.loads(process.stdout.readline())
                if predicate(response): return response
        raise AssertionError('Bridge response timed out')

    def command(action, **kwargs):
        process.stdin.write(json.dumps(dict(action=action, **kwargs)) + '\n'); process.stdin.flush()
        return read_until()

    initial = read_until()
    assert initial['available'] and len(initial['monitors']) == 2 and not config.exists()
    assert initial['monitors'][0]['mode'] == '1920x1080@59.94006Hz'
    assert not command('update', name='eDP-1', patch={'disabled': True})['ok']
    assert not command('update', name='eDP-1', patch={'scale': 0})['ok']
    assert not command('update', name='eDP-1', patch={'mode': '100x100@60'})['ok']
    changed = command('update', name='DP-1', patch={'disabled': False, 'mode': '1280x720@60.00Hz'})
    assert changed['dirty'] and changed['remaining'] <= 15 and not config.exists()
    assert command('update', name='eDP-1', patch={'disabled': True})['ok']
    discarded = command('discard')
    assert not discarded['dirty'] and not discarded['monitors'][0]['disabled'] and discarded['monitors'][1]['disabled']
    command('update', name='eDP-1', patch={'x': -1920, 'transform': 2, 'vrr': 1})
    saved = command('save')
    assert not saved['dirty'] and json.loads(config.read_text())['monitors']['eDP-1'] == {'x': -1920, 'transform': 2, 'vrr': 1}
    command('update', name='eDP-1', patch={'scale': 1.25})
    latest_call = json.loads(state.read_text())['calls'][-1]
    assert 'vrr =' not in latest_call and 'mode =' not in latest_call
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert json.loads(state.read_text())['monitors'][0]['scale'] == 1.25
    command('save')
    retained = json.loads(config.read_text())['monitors']['eDP-1']
    assert retained == {'x': -1920, 'transform': 2, 'vrr': 1, 'scale': 1.25}
    command('update', name='eDP-1', patch={'scale': 1})
    command('save')
    old = config.read_bytes()
    with patch.object(module.os, 'replace', side_effect=OSError('rename failed')):
        try: module.persist({}); raise AssertionError('must fail')
        except OSError: pass
    assert config.read_bytes() == old and not list(config.parent.glob('.monitors-*'))
    assert command('update', name='DP-1', patch={'disabled': False})['ok']
    for mirror in [None, 2, 'DP-1', 'missing']:
        assert not command('update', name='DP-1', patch={'mirror': mirror})['ok']
    mirrored = command('update', name='DP-1', patch={'mirror': 'eDP-1'})
    assert mirrored['ok'] and mirrored['monitors'][1]['mirror'] == 'eDP-1'
    assert 'mirror = "eDP-1"' in json.loads(state.read_text())['calls'][-1]
    assert not command('update', name='eDP-1', patch={'mirror': 'DP-1'})['ok']
    rejected = command('update', name='eDP-1', patch={'disabled': True})
    assert not rejected['ok'] and 'source' in rejected['error']
    assert command('save')['ok']
    assert json.loads(config.read_text())['monitors']['DP-1']['mirror'] == 'eDP-1'
    assert command('update', name='DP-1', patch={'mirror': ''})['ok']
    assert command('refresh')['monitors'][1]['mirror'] == ''
    assert 'mirror = ""' in json.loads(state.read_text())['calls'][-1]
    assert command('discard')['monitors'][1]['mirror'] == 'eDP-1'
    # Removal is saved explicitly and survives restart.
    assert command('update', name='DP-1', patch={'mirror': ''})['ok']
    assert command('save')['ok']
    assert json.loads(config.read_text())['monitors']['DP-1']['mirror'] == ''
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert command('refresh')['monitors'][1]['mirror'] == ''
    assert command('update', name='eDP-1', patch={'disabled': False})['ok']
    assert command('update', name='DP-1', patch={'mirror': 'eDP-1'})['ok']
    assert command('save')['ok']
    # Both outputs count as active, including a mirror being disabled.
    assert command('update', name='DP-1', patch={'disabled': True})['ok']
    assert not command('update', name='eDP-1', patch={'disabled': True})['ok']
    assert not command('update', name='eDP-1', patch={'mirror': 'DP-1'})['ok']
    assert command('discard')['ok']
    # Reverse the mirror relation, then restore without a transient cycle.
    assert command('update', name='DP-1', patch={'mirror': ''})['ok']
    assert command('update', name='eDP-1', patch={'mirror': 'DP-1'})['ok']
    assert command('discard')['ok']
    # A stale saved relation must not combine with a valid preview into a saved cycle.
    stored = config.read_text()
    config.write_text(json.dumps({'version': 1, 'monitors': {'eDP-1': {'mirror': 'DP-1'}}}))
    assert command('update', name='DP-1', patch={'mirror': 'eDP-1'})['ok']
    rejected = command('save')
    assert not rejected['ok'] and rejected['dirty'] and 'cycle' in rejected['error']
    assert command('discard')['ok']
    config.write_text(stored)
    # A source disappearing mid-preview must not break rollback.
    assert command('update', name='DP-1', patch={'mirror': ''})['ok']
    runtime = json.loads(state.read_text()); runtime['monitors'] = runtime['monitors'][1:]; state.write_text(json.dumps(runtime))
    assert command('discard')['ok']
    assert command('refresh')['monitors'][0]['mirror'] == ''
    state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1')]}))
    command('refresh')
    command('update', name='DP-1', patch={'disabled': False})
    runtime = json.loads(state.read_text()); runtime['monitors'] = runtime['monitors'][:1]; state.write_text(json.dumps(runtime))
    assert len(command('refresh')['monitors']) == 1
    assert command('discard')['ok']
    process.stdin.close(); process.wait(timeout=5)
    assert process.returncode == 0

    # Primary selection is immediate, preserves settings, and resolves active outputs only.
    old_config = config.read_text()
    old_state = state.read_text()
    config.write_text(json.dumps({'version': 1, 'monitors': {'eDP-1': {'scale': 1}}}))
    state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1'), monitor('HDMI-A-1', True)]}))
    process = subprocess.Popen(['python3', '-u', str(HELPER)], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    assert read_until()['primary'] == 'DP-1'  # Old version-1 JSON has no primary.
    for name in [None, 2, '', 'missing', 'HDMI-A-1']:
        rejected = command('setPrimary', name=name)
        assert not rejected['ok'] and not rejected['dirty'] and rejected['primary'] == 'DP-1'
        assert 'primary' not in json.loads(config.read_text())
    selected = command('setPrimary', name='eDP-1')
    assert selected['ok'] and selected['primary'] == 'eDP-1' and not selected['dirty'] and selected['remaining'] == 0
    assert not json.loads(state.read_text()).get('calls')
    assert json.loads(config.read_text()) == {'version': 1, 'primary': 'eDP-1', 'monitors': {'eDP-1': {'scale': 1}}}
    command('update', name='eDP-1', patch={'scale': 1.25})
    assert command('setPrimary', name='DP-1')['dirty']
    command('discard')
    assert command('refresh')['primary'] == 'DP-1'
    command('update', name='eDP-1', patch={'scale': 1.25}); command('save')
    assert json.loads(config.read_text())['primary'] == 'DP-1'
    runtime = json.loads(state.read_text()); runtime['monitors'][1]['disabled'] = True; state.write_text(json.dumps(runtime))
    assert command('refresh')['primary'] == 'eDP-1'
    runtime['monitors'] = runtime['monitors'][:1]; state.write_text(json.dumps(runtime))
    assert command('refresh')['primary'] == 'eDP-1'
    process.stdin.close(); process.wait(timeout=5)
    for internal in ['eDP-1', 'LVDS-1', 'DSI-1']:
        assert module.resolve_primary([monitor(internal), monitor('DP-1')], None) == 'DP-1'
        assert module.resolve_primary([monitor(internal)], None) == internal
    assert module.resolve_primary([monitor('DP-1', True)], 'DP-1') == ''
    for args in [[], ['--focus']]:
        state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1')]}))
        subprocess.run(['python3', str(HELPER), 'restore', *args], env=env, check=True)
        runtime = json.loads(state.read_text())
        rules = [code for code in runtime['calls'] if 'hl.workspace_rule(' in code]
        focus = [code for code in runtime['calls'] if 'hl.dsp.focus(' in code]
        assert len(rules) == 1 and 'local name = "DP-1"' in rules[0]
        assert len(focus) == bool(args)
        if args: assert focus == ['hl.dispatch(hl.dsp.focus({ monitor = "DP-1" }))']
    config.write_text(old_config); state.write_text(old_state)

    # A killed bridge still closes its pipe: its detached watchdog restores.
    process = subprocess.Popen(['python3', '-u', str(HELPER)], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    read_until(); command('update', name='eDP-1', patch={'scale': 2})
    process.kill(); process.wait(timeout=3)
    end = time.monotonic()+5
    while time.monotonic()<end and json.loads(state.read_text())['monitors'][0]['scale'] != 1:
        time.sleep(.05)
    assert json.loads(state.read_text())['monitors'][0]['scale'] == 1

    # Actual 15-second watchdog deadline, without any UI timer or input.
    process = subprocess.Popen(['python3', '-u', str(HELPER)], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    read_until(); command('update', name='eDP-1', patch={'scale': 2})
    expired = read_until(lambda response: not response['dirty'], timeout=19)
    assert not expired['ok'] and expired['monitors'][0]['scale'] == 1
    process.stdin.close(); process.wait(timeout=5)

    # Default laptop policy and explicit override on startup.
    state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1')]}))
    config.unlink()
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert json.loads(state.read_text())['monitors'][0]['disabled']
    config.write_text(json.dumps({'version': 1, 'monitors': {'eDP-1': {'disabled': False}}}))
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert not json.loads(state.read_text())['monitors'][0]['disabled']
    state.write_text(json.dumps({'monitors': [monitor('eDP-1', True)]}))
    config.unlink()
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert not json.loads(state.read_text())['monitors'][0]['disabled']

    # The laptop fallback must keep an internal mirror source active.
    config.write_text(json.dumps({'version': 1, 'monitors': {'DP-1': {'mirror': 'eDP-1'}}}))
    state.write_text(json.dumps({'monitors': [monitor('eDP-1', True), monitor('DP-1')]}))
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    runtime = json.loads(state.read_text())
    assert not runtime['monitors'][0]['disabled'] and runtime['monitors'][1]['mirrorOf'] == 'eDP-1'
    # Startup enables the source before the mirror, persists removals and ignores missing sources.
    config.write_text(json.dumps({'version': 1, 'monitors': {'eDP-1': {'disabled': False, 'mirror': 'DP-1'}, 'DP-1': {'disabled': False}}}))
    state.write_text(json.dumps({'monitors': [monitor('eDP-1'), monitor('DP-1', True)]}))
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    runtime = json.loads(state.read_text())
    assert runtime['monitors'][0]['mirrorOf'] == 'DP-1' and not runtime['monitors'][1]['disabled']
    assert 'output = "DP-1"' in runtime['calls'][0]
    state.write_text(json.dumps({'monitors': [monitor('eDP-1')]}))
    subprocess.run(['python3', str(HELPER), 'restore'], env=env, check=True)
    assert json.loads(state.read_text())['monitors'][0].get('mirrorOf', 'none') == 'none'
    for settings in [{'eDP-1': {'mirror': 1}}, {'eDP-1': {'mirror': 'eDP-1'}},
                     {'eDP-1': {'mirror': 'DP-1'}, 'DP-1': {'mirror': 'eDP-1'}}]:
        state.write_text(json.dumps({'monitors': [monitor('eDP-1')]}))
        config.write_text(json.dumps({'version': 1, 'monitors': settings}))
        result = subprocess.run(['python3', str(HELPER), 'restore'], env=env, capture_output=True, text=True)
        assert result.returncode != 0 and not json.loads(state.read_text()).get('calls')

    # One failed mirror detach must not skip unrelated rollback fields.
    current = [monitor('eDP-1'), monitor('DP-1')]
    current[0]['mirror'] = ''
    current[1]['mirror'] = 'eDP-1'
    calls = []
    def failing_apply(name, fields):
        calls.append((name, fields))
        if name == 'DP-1':
            raise RuntimeError('mirror removal rejected')
    with patch.object(module, 'query', return_value=current), patch.object(module, 'apply', side_effect=failing_apply):
        try:
            module.restore({'DP-1': {'mirror': ''}, 'eDP-1': {'scale': 1}})
            raise AssertionError('rollback must report failure')
        except RuntimeError as error:
            assert 'Rollback failed' in str(error)
    assert ('eDP-1', {'scale': 1}) in calls

print('display-settings: PASS (read, validation, preview, discard, save, atomic failure, hotplug, crash, 15s rollback, startup, primary resolution/validation/persistence/restore/focus, mirror apply/remove/cycle/source/persistence/restore)')
