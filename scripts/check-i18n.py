#!/usr/bin/env python3
"""Check UI copy: every I18n.tr() literal has an English entry, and Spanish text is not shown raw.

Source strings are Spanish and translated at runtime through bar/i18n/en.js. A string that is
not wrapped in I18n.tr(), or wrapped but missing from en.js, shows up in Spanish in an English UI.
Exit 1 with the list of problems; use --missing to print only absent keys as JSON lines.
"""
import json
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
BAR = REPO / 'bar'
LITERAL = r'"((?:[^"\\\n]|\\.)*)"'
# I18n.tr() in QML, and tr() in .pragma library JS that receives the translator.
TR = re.compile(r'\btr\(\s*' + LITERAL)
STRING = re.compile(LITERAL)
SPANISH = re.compile(r'[áéíóúñ¿¡ÁÉÍÓÚÑ]|\b(?:el|la|los|las|del|con|para|sin|una|uno|que|por|fondo|abrir|cerrar|'
                     r'guardar|aplicar|buscar|ajustes|ningún|ninguna|ninguno|nada|todo|todos|sistema|atajos|'
                     r'archivos|perfil|reintentar|listo|aplicado|activo|activa|apagado|encendido|conectado|'
                     r'desconectado|volver|siguiente|anterior|hoy|ahora|mañana|ayer|minutos|segundos|horas|'
                     r'carpeta|nuevo|nueva|elige|abre|cambia|copiar|pegar|borrar|eliminar|deshacer)\b', re.I)
# Lines and literals that never reach the screen.
SKIP_LINE = re.compile(r'^\s*(//|\*|/\*)|console\.|objectName\s*:|\bid\s*:|import\s|qsTr\(|\.connect\(|Quickshell\.env\(|'
                       r'command\s*:|\bexec\(|\[\s*"(python3|bash|sh|nmcli|hyprctl|playerctl|wpctl|pactl|notify-send|'
                       r'cliphist|wl-copy|qs|quickshell|curl|loginctl|systemctl|brightnessctl|magick|grim)"')
# Whole files of translatable data: the consumer calls I18n.tr() on their strings.
DATA_FILES = {'bar/Singletons/Settings.js', 'bar/Singletons/UpdateText.js'}
# Files that carry both languages in their own table (first-run setup, shown before the language is chosen).
SELF_TRANSLATED = {'bar/welcome/Setup.qml'}
EXCLUDE = re.compile(r'(regression|probe|demo|preview|capture|stage|benchmark|filmstrip)[^/]*\.qml$|/tests/|/i18n/')


def english_keys():
    text = (BAR / 'i18n/en.js').read_text()
    return {json.loads(f'"{m.group(1)}"') for m in re.finditer(r'^\s*' + LITERAL + r'\s*:', text, re.M)}


def sources():
    for path in sorted(BAR.rglob('*')):
        if path.suffix in ('.qml', '.js') and not EXCLUDE.search(str(path)):
            yield path


def main():
    keys = english_keys()
    missing, raw = {}, []
    for path in sources():
        relative = str(path.relative_to(REPO))
        if relative in SELF_TRANSLATED:
            continue
        for number, line in enumerate(path.read_text().splitlines(), 1):
            # `// i18n-ignore`: never shown (matching words); `// i18n: key`: shown through I18n.tr() elsewhere.
            if SKIP_LINE.search(line) or 'i18n-ignore' in line:
                continue
            as_keys = relative in DATA_FILES or 'i18n: key' in line
            wrapped = set()
            for match in TR.finditer(line):
                value = json.loads(f'"{match.group(1)}"')
                wrapped.add(match.start(1))
                if value and value not in keys:
                    missing.setdefault(value, f'{path.relative_to(REPO)}:{number}')
            for match in STRING.finditer(line):
                value = match.group(1)
                if match.start(1) in wrapped or not value.strip() or not SPANISH.search(value):
                    continue
                if as_keys:
                    decoded = json.loads(f'"{value}"')
                    if decoded not in keys:
                        missing.setdefault(decoded, f'{relative}:{number}')
                    continue
                if '/' in value or value.startswith(('#', '.', '-')) or re.fullmatch(r'[\w.:-]+', value) and not re.search(r'[áéíóúñ]', value):
                    continue
                raw.append(f'{path.relative_to(REPO)}:{number}: "{value}"')
    if '--missing' in sys.argv:
        for value in missing:
            print(json.dumps(value, ensure_ascii=False))
        return 0
    for value, where in missing.items():
        print(f'missing English: {where}: "{value}"')
    for item in raw:
        print(f'not translated: {item}')
    print(f'{len(missing)} missing translations, {len(raw)} unwrapped Spanish strings')
    return 1 if missing or raw else 0


if __name__ == '__main__':
    sys.exit(main())
