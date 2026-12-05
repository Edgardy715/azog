"""Render the official header from the current Matugen palette, once per change."""
import json
import base64
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def generate(source, cache, palette):
    if palette.get('version') != 1 or palette.get('generator') != 'matugen':
        raise ValueError('Unsupported Matugen palette')
    colors = {role: palette['colors'][role] for role in
              ('primary', 'on_surface', 'on_surface_variant')}
    if any(not isinstance(c, str) or not re.fullmatch(r'#[0-9a-fA-F]{6}', c)
           for c in colors.values()):
        raise ValueError('Invalid Matugen color')
    svg = (source / 'azog-header.svg').read_text().replace('#ffffff', colors['primary'])
    header = json.loads((source / 'header.jsonc').read_text())
    header['logo']['source'] = str(cache / 'azog-header.png')
    header['modules'][0]['format'] = '{user-name}@{host-name}'
    config = json.loads((source / 'config.jsonc').read_text())
    files = {'azog-header.svg': svg, 'header.jsonc': json.dumps(header),
             'config.jsonc': json.dumps(config)}
    cache.mkdir(parents=True, exist_ok=True)
    if not (cache / 'azog-header.png').exists() or any(
            not (cache / name).exists() or (cache / name).read_text() != text
            for name, text in files.items()):
        with tempfile.TemporaryDirectory(dir=cache) as tmp:
            tmp = Path(tmp)
            for name, text in files.items():
                (tmp / name).write_text(text)
            subprocess.run(['magick', '-background', 'none', str(tmp / 'azog-header.svg'),
                            str(tmp / 'azog-header.png')], check=True, capture_output=True)
            for name in ['azog-header.png', *files]:
                (tmp / name).replace(cache / name)
    return cache


def graphic(path, refresh=False):
    # Stable virtual placement lets Kitty recolor existing images in scrollback.
    filename = base64.b64encode(os.fsencode(path)).decode('ascii')
    output = f'\033_Ga=T,f=100,t=f,U=1,i=4282959,c=24,r=3,q=2;{filename}\033\\'
    if not refresh:
        output += '\n'
        for row in ('\u0305', '\u030d', '\u030e'):
            columns = 8 if row == '\u030e' else 24
            output += '\033[38;2;65;90;79m\U0010eeee' + row + '\u0305' + '\U0010eeee' * (columns - 1) + '\033[39m'
            if row != '\u030e':
                output += '\n'
    return output


def main():
    home = Path.home()
    config = Path(os.environ.get('XDG_CONFIG_HOME') or home / '.config')
    cache = Path(os.environ.get('XDG_CACHE_HOME') or home / '.cache')
    try:
        palette = json.loads((cache / 'matugen/palette.json').read_text())
        directory = generate(config / 'fastfetch', cache / 'fastfetch/azog', palette)
        if sys.argv[1:] in (['--display'], ['--refresh']):
            print(graphic(directory / 'azog-header.png', sys.argv[1] == '--refresh'), end='')
        else:
            print(directory)
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        print(f'Fastfetch: no se pudo aplicar Matugen ({error}); usando perfil base.', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
