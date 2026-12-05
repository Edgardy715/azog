#!/usr/bin/env python3
"""Build AzogMark.ttf: the official v2 symbol as one glyph at U+E900.

Needs fontTools (build-time only; the generated TTF is committed).
"""
import re
from pathlib import Path
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'assets/brand/logo/azog-mark-white.svg'
OUT = ROOT / 'assets/fonts/AzogMark.ttf'
CODEPOINT = 0xE900
ADVANCE, WIDTH, BASE = 1400, 1400, -260  # two cells wide (a space follows it); mark width; bottom edge

d = re.search(r'<path d="([^"]+)"', SOURCE.read_text()).group(1)
# Symbol bounds in its own path space (y grows downward).
x0, x1, y0, y1 = -82.84, 116.78, -116.82, 79.95
s = WIDTH / (x1 - x0)
pen = TTGlyphPen(None)
parse_path(d, TransformPen(Cu2QuPen(pen, 1.0, reverse_direction=True),
                           (s, 0, 0, -s, (ADVANCE - WIDTH) / 2 - x0 * s, BASE + y1 * s)))
glyph = pen.glyph()

fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder(['.notdef', 'azog'])
fb.setupCharacterMap({CODEPOINT: 'azog'})
fb.setupGlyf({'.notdef': TTGlyphPen(None).glyph(), 'azog': glyph})
fb.setupHorizontalMetrics({'.notdef': (ADVANCE, 0), 'azog': (ADVANCE, 0)})
fb.setupHorizontalHeader(ascent=800, descent=-200)
fb.setupNameTable({'familyName': 'Azog Mark', 'styleName': 'Regular'})
fb.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
fb.setupPost()
OUT.parent.mkdir(exist_ok=True)
fb.save(OUT)
print(OUT)
