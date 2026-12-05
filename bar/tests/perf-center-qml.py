#!/usr/bin/env python3
"""Performance Center QML regression in an isolated offscreen quickshell (never the user's shell)."""
from pathlib import Path
import subprocess
import sys

runner = Path(__file__).resolve().parent / "activity-qml.py"
sys.exit(subprocess.run([sys.executable, str(runner), "bar/perf-center-regression.qml"]).returncode)
