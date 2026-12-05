#!/usr/bin/env python3
"""Check local links in maintained distribution docs (no network required)."""
import re
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
errors = []
for document in [ROOT / "README.md", *sorted((ROOT / "docs").glob("*.md"))]:
    text = document.read_text()
    targets = re.findall(r"!?\[[^\]]*\]\(([^)]+)\)", text)
    targets += re.findall(r'(?:src|href)="([^"]+)"', text)
    for target in targets:
        if target.startswith(("http:", "https:", "mailto:", "#")):
            continue
        path = unquote(target.split("#", 1)[0])
        if not (document.parent / path).exists():
            errors.append(f"{document.relative_to(ROOT)}: missing {target}")
if errors:
    raise SystemExit("\n".join(errors))
print("Maintained documentation links OK")
