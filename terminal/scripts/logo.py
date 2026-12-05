#!/usr/bin/env python3
"""Rasterize the approved Azog symbol into terminal quadrant blocks."""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'assets/brand/logo/azog-mark-white.svg'
# Kitty cell ~9.3x24 px and a nearly square symbol: 40 columns x 15 rows keep the circle.
# Each cell is filled with the Unicode block that best imitates the real edge (eighths, halves
# and quadrants on an 8x8 grid): smooth curves with no background color or font dependency.
COLS, ROWS = 40, 15
N = 8


def glyphs():
    """Máscaras 8x8 (conjunto de píxeles) de cada bloque candidato."""
    full = {(x, y) for x in range(N) for y in range(N)}
    out = {' ': set(), '█': full}
    for k in range(1, 8):
        out['▁▂▃▄▅▆▇'[k - 1]] = {(x, y) for (x, y) in full if y >= N - k}
        out['▏▎▍▌▋▊▉'[7 - k]] = {(x, y) for (x, y) in full if x < k}
    out['▀'] = {(x, y) for (x, y) in full if y < 4}
    out['▐'] = {(x, y) for (x, y) in full if x >= 4}
    out['▔'] = {(x, y) for (x, y) in full if y < 1}
    out['▕'] = {(x, y) for (x, y) in full if x >= 7}
    quads = {'▘': (0, 0), '▝': (1, 0), '▖': (0, 1), '▗': (1, 1)}
    cell = {name: {(x, y) for (x, y) in full if x // 4 == qx and y // 4 == qy}
            for name, (qx, qy) in quads.items()}
    out.update(cell)
    out['▚'] = cell['▘'] | cell['▗']
    out['▞'] = cell['▝'] | cell['▖']
    out['▙'] = cell['▘'] | cell['▖'] | cell['▗']
    out['▛'] = cell['▘'] | cell['▝'] | cell['▖']
    out['▜'] = cell['▘'] | cell['▝'] | cell['▗']
    out['▟'] = cell['▝'] | cell['▖'] | cell['▗']
    return out


def render():
    width, height = COLS * N, ROWS * N
    pixels = subprocess.run([
        'magick', '-background', 'black', '-density', '600', str(SOURCE),
        '-alpha', 'remove', '-trim', '+repage', '-resize', f'{width}x{height}!',
        '-colorspace', 'Gray', '-depth', '8', 'gray:-',
    ], check=True, capture_output=True).stdout
    assert len(pixels) == width * height, 'Unexpected raster size'
    shapes = glyphs()
    rows = []
    for r in range(ROWS):
        row = ''
        for c in range(COLS):
            lit = {(x, y) for x in range(N) for y in range(N)
                   if pixels[(r * N + y) * width + c * N + x] >= 128}
            row += min(shapes, key=lambda g: (len(shapes[g] ^ lit), g != ' '))
        rows.append(row.rstrip())
    art = '\n'.join(rows).strip('\n') + '\n'
    assert '█' in art and len(rows) == ROWS
    return art


if __name__ == '__main__':
    art = render()
    (ROOT / 'terminal/fastfetch/azog.txt').write_text(art)
    dashboard = ROOT / 'terminal/nvim/lua/plugins/dashboard.lua'
    text = dashboard.read_text()
    start = text.index('      opts.dashboard.preset.header = [[')
    end = text.index(']]', start) + 2
    text = text[:start] + '      opts.dashboard.preset.header = [[\n' + art + ']]' + text[end:]
    dashboard.write_text(text)
