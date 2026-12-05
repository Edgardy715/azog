"""Check palette changes, cache reuse and unclipped official contours."""
import importlib.util
import json
import subprocess
import tempfile
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / 'fastfetch'
spec = importlib.util.spec_from_file_location('theme', SOURCE / 'theme.py')
theme = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme)

with tempfile.TemporaryDirectory() as tmp:
    cache = Path(tmp) / 'theme'
    palette = {'version': 1, 'generator': 'matugen', 'colors': {
        'primary': '#ef3545', 'on_surface': '#eeeeee', 'on_surface_variant': '#bbbbbb'}}
    theme.generate(SOURCE, cache, palette)
    first = (cache / 'azog-header.png').read_bytes()
    stamp = (cache / 'azog-header.png').stat().st_mtime_ns
    theme.generate(SOURCE, cache, palette)
    assert (cache / 'azog-header.png').stat().st_mtime_ns == stamp, 'Unchanged palette rerendered'
    palette['colors']['primary'] = '#357def'
    theme.generate(SOURCE, cache, palette)
    assert (cache / 'azog-header.png').read_bytes() != first, 'Image ignored palette change'
    config = json.loads((cache / 'config.jsonc').read_text())
    assert config['display']['color']['keys'] == 'white', 'Keys must follow live ANSI palette'
    assert config['display']['color']['output'] == 'default', 'Values must follow live foreground'
    header = json.loads((cache / 'header.jsonc').read_text())
    assert header['modules'][0]['format'] == '{user-name}@{host-name}'
    title = subprocess.run(['fastfetch', '--config', str(cache / 'header.jsonc'), '--logo', 'none'],
                           capture_output=True, text=True)
    assert title.returncode == 0 and 'Error:' not in title.stdout, title.stdout
    assert '#357def' in (cache / 'azog-header.svg').read_text()
    rgba = subprocess.check_output(['magick', str(cache / 'azog-header.png'), '-depth', '8', 'rgba:-'])
    w, h = 720, 216
    assert len(rgba) == w * h * 4
    alpha = rgba[3::4]
    assert max(alpha) == 255
    assert not any(alpha[:w] + alpha[-w:] + alpha[::w] + alpha[w-1::w]), 'Contours touch canvas edge'
    assert bytes.fromhex('357def') + b'\xff' in rgba, 'PNG did not adopt primary color'
    palette['colors']['primary'] = 'invalid'
    try:
        theme.generate(SOURCE, cache, palette)
        raise AssertionError('Invalid palette accepted')
    except ValueError:
        pass
    assert '#357def' in (cache / 'azog-header.svg').read_text(), 'Invalid palette changed cache'
    initial = theme.graphic(cache / 'azog-header.png')
    refresh = theme.graphic(cache / 'azog-header.png', refresh=True)
    assert initial.startswith(refresh)
    assert initial.count('\U0010eeee') == 56
    assert 'i=4282959,c=24,r=3,q=2;' in refresh
    assert '\n' not in refresh and '\r' not in refresh and '\U0010eeee' not in refresh
    assert initial.rsplit('\n', 1)[-1].count('\U0010eeee') == 8, 'Username must align beneath wordmark'
print('Fastfetch theme: palette change, RGB pixels, cache, margins and invalid input PASS')
