"""Lectura de archivos y transiciones IANA para el motor JS de QML."""

from datetime import datetime, timezone
from glob import glob
import json
from pathlib import Path
import re
import subprocess
import sys
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError


def calendars(patterns):
    files = set()
    for pattern in patterns:
        try:
            path = Path(pattern).expanduser()
            matches = [path] if path.exists() else map(Path, glob(str(path), recursive=True))
            for match in matches:
                candidates = match.rglob("*.ics") if match.is_dir() else [match]
                files.update(file.resolve() for file in candidates
                             if file.suffix.lower() == ".ics" and file.is_file())
        except (OSError, RuntimeError):
            continue
    for file in sorted(files):
        try:
            yield file.read_text(encoding="utf-8-sig", errors="replace")
        except OSError:
            continue


def transitions(zone):
    try:
        ZoneInfo(zone)
        output = subprocess.check_output(
            ["zdump", "-i", "-c", "1800,2501", "--", zone],
            text=True, stderr=subprocess.DEVNULL, env={"LC_ALL": "C"},
        )
    except (OSError, ValueError, ZoneInfoNotFoundError, subprocess.SubprocessError):
        return None
    result = []
    for line in output.splitlines():
        fields = line.split("\t")
        if len(fields) < 3:
            continue
        date, clock, raw_offset = fields[:3]
        digits = raw_offset[1:].ljust(6, "0")
        seconds = int(digits[:2]) * 3600 + int(digits[2:4]) * 60 + int(digits[4:])
        offset = seconds * (1000 if raw_offset.startswith("+") else -1000)
        if date == "-":
            result.append([0, 0, offset])
        elif result:
            wall_time = datetime.fromisoformat(f"{date}T{clock}")
            wall = int(wall_time.replace(tzinfo=timezone.utc).timestamp() * 1000)
            utc = wall - offset
            # RFC 5545: primera hora repetida y offset anterior en el salto.
            result.append([utc, max(wall, utc + result[-1][2]), offset])
    return result or None


def main():
    display_zone, *patterns = sys.argv[1:]
    sources = list(calendars(patterns))
    names = {display_zone} if sources and display_zone not in ("system", "UTC") else set()
    for source in sources:
        text = re.sub(r"\n[ \t]", "", source)
        for line in re.findall(r"^(?:DTSTART|DTEND|EXDATE);[^\n]+", text, re.MULTILINE | re.IGNORECASE):
            match = re.match(r'((?:[^:"\n]|"[^"]*")+):', line)
            if match:
                zone = re.search(r';TZID=(?:"([^"]+)"|([^;]+))', match[1], re.IGNORECASE)
                if zone:
                    names.add(zone[1] or zone[2])
    zones = {name: table for name in sorted(names) if (table := transitions(name))}
    print(json.dumps({"sources": sources, "zones": zones}))


if __name__ == "__main__":
    main()
