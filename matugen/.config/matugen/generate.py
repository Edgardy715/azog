#!/usr/bin/env python3
"""Generate and publish one Matugen palette and its native templates."""

import argparse
import fcntl
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time


ROLES = (
    "surface", "background", "on_surface", "on_surface_variant", "primary",
    "on_primary", "primary_container", "on_primary_container", "secondary",
    "on_secondary", "secondary_container", "on_secondary_container", "tertiary",
    "on_tertiary", "tertiary_container", "on_tertiary_container", "error",
    "on_error", "error_container", "on_error_container", "outline",
    "outline_variant", "surface_container", "surface_container_low", "surface_container_high",
    "surface_container_highest", "surface_container_lowest",
)
HEX = re.compile(r"^#[0-9a-fA-F]{6}$")
THEMES = Path(__file__).resolve().parents[3] / "bar/themes"
TEMPLATE_TOKEN = re.compile(r"{{\s*(colors|base16)\.(\w+)\.default\.(\w+)\s*}}")


ANSI_ACCENTS = {"ansi_red": "#e5484d", "ansi_green": "#46a758", "ansi_yellow": "#f5d90a",
                "ansi_magenta": "#ab4aba", "ansi_cyan": "#05a2c2"}


class WallpaperAppliedError(RuntimeError):
    """The live wallpaper changed, but its palette could not be published."""


class PaletteReloadError(RuntimeError):
    """The palette was published, but a running Isla could not load it."""


def color(value, label):
    if isinstance(value, dict):
        value = value.get("color") or value.get("hex")
    if not isinstance(value, str) or not HEX.fullmatch(value):
        raise ValueError(f"Matugen returned an invalid {label}: {value!r}")
    return value.lower()


def normalize_dump(raw, mode):
    colors = raw.get("colors")
    if not isinstance(colors, dict):
        raise ValueError("Matugen JSON has no colors object")
    # Matugen 4 uses colors.role.dark/light.color; older releases used
    # colors.dark/light.role. Preserve both explicit schemes in our API.
    if isinstance(colors.get("dark"), dict):
        schemes = {
            branch: {role: color(colors[branch][role], f"{branch}.{role}")
                     for role in ROLES}
            for branch in ("dark", "light")
        }
    else:
        schemes = {
            branch: {role: color(colors[role][branch], f"{branch}.{role}")
                     for role in ROLES}
            for branch in ("dark", "light")
        }
    # Preserve every native role for consumers such as Neovim, not just the UI minimum.
    if isinstance(colors.get("dark"), dict):
        for branch in ("dark", "light"):
            for role, entry in colors[branch].items():
                schemes[branch][role] = color(entry, f"{branch}.{role}")
    else:
        for role, entries in colors.items():
            for branch in ("dark", "light"):
                if isinstance(entries, dict) and branch in entries:
                    schemes[branch][role] = color(entries[branch], f"{branch}.{role}")
    selected = schemes[mode]
    base16 = raw.get("base16")
    if not isinstance(base16, dict):
        raise ValueError("Matugen JSON has no native base16 colors")
    # Base16 ANSI order: 0=base00, 1=base08, 2=base0B, 3=base0A,
    # 4=base0D, 5=base0E, 6=base0C, 7=base05, then bright variants.
    ansi = ("base00", "base08", "base0b", "base0a", "base0d", "base0e",
            "base0c", "base05", "base03", "base08", "base0b", "base0a",
            "base0d", "base0e", "base0c", "base07")
    terminal = {}
    for index, name in enumerate(ansi):
        entry = base16[name]
        if isinstance(entry, dict) and mode in entry:
            entry = entry[mode]
        terminal[f"color{index}"] = color(entry, f"base16.{name}.{mode}")
    # Readable accents: Matugen's blended custom colors, with primary as blue.
    accents = {1: "ansi_red", 2: "ansi_green", 3: "ansi_yellow", 4: "primary",
               5: "ansi_magenta", 6: "ansi_cyan"}
    for index, role in accents.items():
        if role in selected:
            terminal[f"color{index}"] = terminal[f"color{index + 8}"] = selected[role]
    # Kitty's native template uses base00/base05. Keep the canonical terminal
    # surface identical so Starship contrast is calculated on the actual canvas.
    terminal.update(background=terminal["color0"],
                    foreground=terminal["color7"], cursor=selected["primary"])
    return schemes, terminal


def _luminance(hex_value):
    channels = [int(hex_value[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in channels]
    return sum(v * weight for v, weight in zip(linear, (0.2126, 0.7152, 0.0722)))


def contrast(a, b):
    low, high = sorted((_luminance(a), _luminance(b)))
    return (high + 0.05) / (low + 0.05)


def readable(value, backgrounds, ratio):
    """Return value, or its nearest tint/shade, with at least ratio against every background.

    Mixing toward white or black keeps the wallpaper hue; the colour only moves as far as needed.
    """
    if all(contrast(value, bg) >= ratio for bg in backgrounds):
        return value
    base = [int(value[i:i + 2], 16) for i in (1, 3, 5)]
    best = None
    for target in (0, 255):
        for step in range(1, 101):
            mixed = "#" + "".join(f"{round(c + (target - c) * step / 100):02x}" for c in base)
            worst = min(contrast(mixed, bg) for bg in backgrounds)
            if worst >= ratio:
                if best is None or step < best[0]:
                    best = (step, mixed)
                break
    if best:
        return best[1]
    # No tint reaches the ratio on every background: take the extreme that gets closest.
    return max(("#000000", "#ffffff"), key=lambda c: min(contrast(c, bg) for bg in backgrounds))


# (foreground role, minimum contrast against every surface) — text must stay legible.
TEXT_FLOORS = (("on_surface", 7), ("on_background", 7), ("on_surface_variant", 4.5),
               ("primary", 4.5), ("secondary", 4.5), ("tertiary", 4.5), ("error", 4.5),
               ("outline", 3), *((name, 4.5) for name in ANSI_ACCENTS))
SURFACES = ("surface", "background", "surface_container", "surface_container_high",
            "surface_container_highest")
# Filled roles: (fill, text drawn on it).
FILLS = tuple((role, "on_" + role) for role in (
    "primary", "secondary", "tertiary", "error", "primary_container", "secondary_container",
    "tertiary_container", "error_container"))


def guard_scheme(scheme):
    """Guarantee readable text for one Material scheme without leaving the wallpaper's hues."""
    colors = dict(scheme)
    surfaces = [colors[name] for name in SURFACES if name in colors]
    for role, ratio in TEXT_FLOORS:
        if role in colors:
            colors[role] = readable(colors[role], surfaces, ratio)
    for fill, text in FILLS:
        if fill in colors and text in colors:
            colors[text] = readable(colors[text], [colors[fill]], 4.5)
    return colors


def guard_base16(colors, base16):
    """Rebuild the terminal ramp from guarded roles; Matugen's own ramp can end below the canvas."""
    surfaces = [colors["surface"], colors["surface_container_highest"]]
    ramp = {"base00": colors["surface"], "base01": colors["surface_container"],
            "base02": colors["surface_container_highest"],
            "base03": readable(colors["outline"], surfaces, 4.5),
            "base04": colors["on_surface_variant"], "base05": colors["on_surface"],
            "base06": colors["on_surface"], "base07": readable(colors["on_surface"], surfaces, 10)}
    for index in range(8, 16):
        name = f"base{index:02x}"
        ramp[name] = readable(base16[name], surfaces, 4.5)
    return ramp


def configured_theme(config_home):
    settings = Path(os.environ.get("AZOG_CONFIG") or os.environ.get("ISLA_CONFIG")
                    or config_home / "isla/shell.json")
    try:
        mode = json.loads(settings.read_text()).get("theme", {}).get("mode")
    except (OSError, ValueError, AttributeError):
        return "dynamic"
    if isinstance(mode, str) and re.fullmatch(r"[a-z0-9-]+", mode) and (THEMES / (mode + ".json")).is_file():
        return mode
    return "dynamic"


def fixed_palette(theme):
    if not re.fullmatch(r"[a-z0-9-]+", theme):
        raise ValueError(f"Invalid theme ID: {theme}")
    definition = json.loads((THEMES / (theme + ".json")).read_text(encoding="utf-8"))
    mode = definition["kind"]
    if definition["id"] != theme or mode not in ("dark", "light"):
        raise ValueError(f"Invalid theme definition: {theme}")
    p = {key: color(value, f"{theme}.{key}") for key, value in definition["palette"].items()}
    bg, fg = p["background"], p["foreground"]

    def ink(hex_value):
        channels = [int(hex_value[i:i + 2], 16) / 255 for i in (1, 3, 5)]
        linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in channels]
        y = sum(v * weight for v, weight in zip(linear, (0.2126, 0.7152, 0.0722)))
        return "#000000" if y >= 0.179 else "#ffffff"

    colors = dict(background=bg, on_background=fg, surface=bg, on_surface=fg,
                  on_surface_variant=p["subtle"], outline=p["subtle"], outline_variant=p["muted"],
                  surface_variant=p["high"], surface_container_lowest=p["low"],
                  surface_container_low=bg, surface_container=p["surface"],
                  surface_container_high=p["surface"], surface_container_highest=p["high"],
                  surface_dim=p["low"], surface_bright=p["high"], surface_tint=p["primary"],
                  inverse_surface=fg, inverse_on_surface=bg, inverse_primary=p["primary"],
                  shadow="#000000", scrim="#000000", source_color=p["primary"])
    for role, key in (("primary", "primary"), ("secondary", "secondary"),
                      ("tertiary", "tertiary"), ("error", "red")):
        accent = p[key]
        colors.update({role: accent, f"on_{role}": ink(accent),
                       f"{role}_container": p["high"], f"on_{role}_container": fg})
        if role != "error":
            colors.update({f"{role}_fixed": accent, f"{role}_fixed_dim": accent,
                           f"on_{role}_fixed": ink(accent), f"on_{role}_fixed_variant": ink(accent)})
    colors.update({name: p[name.removeprefix("ansi_")] for name in ANSI_ACCENTS})
    base16 = {f"base{i:02x}": p[key] for i, key in enumerate((
        "background", "surface", "high", "muted", "subtle", "foreground", "foreground", "foreground",
        "red", "red", "yellow", "green", "cyan", "primary", "magenta", "secondary"))}
    # Reuse the terminal mapping so Kitty, Starship and the JSON agree.
    raw = dict(colors={mode: colors, ("dark" if mode == "light" else "light"): colors}, base16=base16)
    _, terminal = normalize_dump(raw, mode)
    return mode, colors, base16, terminal


def render_fixed(entries, generation, colors, base16):
    groups = {"colors": colors, "base16": base16}

    def replace(match):
        group, role, representation = match.groups()
        value = groups[group][role]
        if representation == "hex":
            return value
        if representation == "hex_stripped":
            return value[1:]
        channel = {"red": 1, "green": 3, "blue": 5}[representation]
        return str(int(value[channel:channel + 2], 16))

    for source, target in entries:
        content = TEMPLATE_TOKEN.sub(replace, source.read_text(encoding="utf-8"))
        if "{{" in content or "{%" in content:
            raise ValueError(f"Unsupported token in {source.name}")
        output = generation / target
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(content, encoding="utf-8")


def safe_relative(value, label):
    path = Path(value)
    if not value or path.is_absolute() or any(part in (".", "..") for part in path.parts):
        raise ValueError(f"Unsafe {label} path: {value!r}")
    return path


def load_manifest(config_dir):
    path = config_dir / "templates" / "manifest.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(manifest, list):
        raise ValueError("Template manifest must be a list")
    seen = {"palette.json"}
    entries = []
    for entry in manifest:
        if not isinstance(entry, dict):
            raise ValueError("Template manifest entries must be objects")
        source = safe_relative(entry["input"], "input")
        target = safe_relative(entry["output"], "output")
        if str(target) in seen:
            raise ValueError(f"Duplicate template output: {target}")
        seen.add(str(target))
        input_path = config_dir / "templates" / source
        if not input_path.is_file() or not input_path.resolve().is_relative_to((config_dir / "templates").resolve()):
            raise ValueError(f"Template does not exist inside template directory: {source}")
        entries.append((input_path, target))
    return entries


def toml_string(value):
    return json.dumps(str(value), ensure_ascii=False)


def write_config(path):
    # Matugen only extracts colours; templates render from the contrast-guarded palette.
    lines = ["[config]", "# Intentionally no wallpaper command or reload hooks.", "",
             "# Terminal accents: base16 is near-background on dark wallpapers.",
             "[config.custom_colors]"]
    lines += [f"{name} = {toml_string(hex_)}" for name, hex_ in ANSI_ACCENTS.items()]
    path.write_text("\n".join(lines + ["", "[templates]", ""]), encoding="utf-8")


def run_matugen(binary, config, wall, mode, json_output):
    command = [binary, "-c", str(config), "-m", mode, "--source-color-index", "0"]
    if json_output:
        command += ["--json", "hex"]
    command += ["image", str(wall)]
    result = subprocess.run(command, text=True, capture_output=True)
    if result.returncode:
        detail = (result.stderr or result.stdout).strip()
        raise RuntimeError(f"Matugen failed ({result.returncode}): {detail}")
    return result.stdout


def replace_symlink(path, target):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        temporary.symlink_to(target)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def publish_links(cache, entries, create=True):
    outputs = cache / "outputs"
    for _, target in entries:
        destination = outputs / target
        expected = Path(os.path.relpath(cache / "current" / target, destination.parent))
        if destination.exists() and not destination.is_symlink():
            raise RuntimeError(f"Refusing to replace non-symlink output: {destination}")
        if destination.is_symlink() and os.readlink(destination) != str(expected):
            raise RuntimeError(f"Refusing to replace foreign output symlink: {destination}")
    metadata = {"palette.json": "current/palette.json",
                "current-wallpaper": "current/wallpaper",
                "wallpaper.txt": "current/wallpaper.txt"}
    for name, expected in metadata.items():
        link = cache / name
        if link.exists() and not link.is_symlink():
            raise RuntimeError(f"Refusing to replace non-symlink metadata: {link}")
        if link.is_symlink() and os.readlink(link) != expected:
            raise RuntimeError(f"Refusing to replace foreign metadata symlink: {link}")
    if create:
        for _, target in entries:
            destination = outputs / target
            expected = Path(os.path.relpath(cache / "current" / target, destination.parent))
            if not destination.is_symlink():
                replace_symlink(destination, expected)
        for name, expected in metadata.items():
            link = cache / name
            if not link.is_symlink():
                replace_symlink(link, expected)


def optional(command, label, allowed_codes=()):
    if shutil.which(command[0]) is None:
        return
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=3)
    except subprocess.TimeoutExpired:
        print(f"matugen: optional {label} reload timed out", file=sys.stderr)
        return
    if result.returncode and result.returncode not in allowed_codes:
        print(f"matugen: optional {label} reload failed: {(result.stderr or result.stdout).strip()}", file=sys.stderr)


def running(name):
    if shutil.which("pgrep") is None:
        return False
    try:
        return subprocess.run(["pgrep", "-x", name], capture_output=True, timeout=3).returncode == 0
    except subprocess.TimeoutExpired:
        return False


def reload_isla(config_home):
    binary = shutil.which("quickshell")
    if not binary:
        return True
    shell = config_home / "quickshell" / "azog"
    try:
        instances = subprocess.run([binary, "-p", str(shell), "list", "--json"],
                                   capture_output=True, text=True, timeout=3)
        if instances.returncode:
            raise RuntimeError((instances.stderr or instances.stdout).strip())
        if not json.loads(instances.stdout):
            return True
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        print(f"matugen: could not determine whether Isla is running: {error}", file=sys.stderr)
        return True
    try:
        result = subprocess.run([binary, "-p", str(shell), "ipc", "call", "azog", "reloadColors"],
                                capture_output=True, text=True, timeout=3)
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"matugen: Isla palette reload failed: {error}", file=sys.stderr)
        return False
    if result.returncode:
        print(f"matugen: Isla palette reload failed: {(result.stderr or result.stdout).strip()}",
              file=sys.stderr)
        return False
    return True


def reload_clients(config_home):
    starship = config_home / "starship" / "matugen.py"
    if starship.is_file():
        optional([sys.executable, str(starship)], "Starship")
    # --no-config disables universal-variable persistence in current Fish.
    optional(["fish", "-c",
              "set -U matugen_sync_signal (date +%s%N)"], "Fish")
    # FileView may watch the old symlink target after current is atomically
    # replaced. Address the exact shell configuration, not another instance.
    isla_reloaded = reload_isla(config_home)
    optional(["hyprctl", "reload"], "Hyprland")
    for name, label in (("kitty", "Kitty"), ("nvim", "Neovim")):
        if running(name):
            # Exit 1 means the process disappeared between pgrep and pkill.
            optional(["pkill", "-USR1", "-x", name], label, allowed_codes=(1,))
    return isla_reloaded


def transition_fps():
    try:
        result = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True,
                                text=True, timeout=1, check=True)
        monitors = json.loads(result.stdout)
        if not isinstance(monitors, list):
            return 144
        rates = [float(item["refreshRate"]) for item in monitors
                 if isinstance(item, dict) and not item.get("disabled") and math.isfinite(float(item.get("refreshRate", 0)))
                 and float(item.get("refreshRate", 0)) > 0]
        if rates:
            return min(240, max(30, math.ceil(max(rates))))
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        pass
    return 144


def gtk_settings_paths(config_home):
    paths = [config_home / f"gtk-{version}.0/settings.ini" for version in (3, 4)]
    for path in paths:
        if path.is_symlink() or path.parent.is_symlink():
            raise RuntimeError(f"Refusing to replace linked GTK settings: {path}")
    return paths


def sync_gtk_mode(config_home, mode):
    for path in gtk_settings_paths(config_home):
        text = path.read_text() if path.exists() else "[Settings]\n"
        value = f"gtk-application-prefer-dark-theme={int(mode == 'dark')}"
        if re.search(r"(?m)^gtk-application-prefer-dark-theme\s*=", text):
            text = re.sub(r"(?m)^gtk-application-prefer-dark-theme\s*=.*$", value, text)
        elif re.search(r"(?m)^\[Settings\]\s*$", text):
            text = re.sub(r"(?m)^(\[Settings\])\s*$", lambda match: match[1] + "\n" + value, text, count=1)
        else:
            text += "\n[Settings]\n" + value + "\n"
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as temporary:
            temporary.write(text)
            temporary_path = Path(temporary.name)
        try:
            if path.exists():
                shutil.copymode(path, temporary_path)
            os.replace(temporary_path, path)
        finally:
            temporary_path.unlink(missing_ok=True)


def desktop_mode(cache):
    if shutil.which("gsettings"):
        try:
            result = subprocess.run(
                ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"],
                capture_output=True, text=True, timeout=3)
            preference = result.stdout.strip().strip("'")
            if result.returncode == 0 and preference in ("prefer-light", "prefer-dark"):
                return "dark" if preference == "prefer-dark" else "light"
        except (OSError, subprocess.TimeoutExpired):
            pass
    # No desktop preference (including default) preserves the published mode.
    try:
        published = json.loads((cache / "palette.json").read_text())
        mode = published.get("dynamicMode", published["mode"])
        if mode in ("dark", "light"):
            return mode
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return "dark"


def transition_origin(value):
    try:
        x, y = map(float, value.split(","))
        if 0 <= x <= 1 and 0 <= y <= 1:
            # awww uses a bottom-left origin and decimals denote screen fractions.
            return f"{x},{1 - y}"
    except (ValueError, TypeError):
        pass
    raise argparse.ArgumentTypeError("origin must be two normalized coordinates between 0 and 1")


OVERRIDES = "monitor-wallpapers.json"


def monitor_names():
    """Enabled outputs as Hyprland names them; empty when Hyprland does not answer."""
    try:
        result = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, timeout=1, check=True)
        monitors = json.loads(result.stdout)
        return [item["name"] for item in monitors if isinstance(item, dict) and not item.get("disabled")
                and isinstance(item.get("name"), str)] if isinstance(monitors, list) else []
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        return []


def load_overrides(cache):
    """Monitor name -> wallpaper that monitor shows instead of the shared one."""
    try:
        data = json.loads((cache / OVERRIDES).read_text())
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict):
        return {}
    return {name: path for name, path in data.items()
            if isinstance(name, str) and isinstance(path, str) and Path(path).is_file()}


def save_overrides(cache, overrides):
    temporary = cache / (OVERRIDES + ".tmp")
    temporary.write_text(json.dumps(overrides, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    os.replace(temporary, cache / OVERRIDES)


def awww_command(wall, outputs, reduce_motion, origin, instant=False):
    binary = shutil.which("awww")
    if not binary:
        raise RuntimeError("awww executable is unavailable")
    command = [binary, "img", str(wall)]
    if outputs is not None:
        command += ["--outputs", ",".join(outputs)]
    if instant:
        return command + ["--transition-type", "none"]
    return command + ["--transition-type", "none" if reduce_motion else "grow",
                      "--transition-pos", origin or "top", "--transition-duration", "1.45",
                      "--transition-bezier", "0.65,0,0.35,1", "--transition-step", "35",
                      "--transition-fps", str(144 if reduce_motion else transition_fps())]


def shared_outputs(overrides):
    """Outputs the shared wallpaper paints: None (all of them) unless some monitor has its own."""
    if not overrides:
        return None
    return [name for name in monitor_names() if name not in overrides]


def apply_monitor(args, cache):
    """--output, --clear-output and --restore: change the image on screen, never the palette."""
    overrides = load_overrides(cache)
    marker = cache / "current-wallpaper"
    shared = marker.resolve() if marker.is_file() else None
    if args.restore:
        outputs = shared_outputs(overrides)
        if shared is not None and outputs != []:
            subprocess.run(awww_command(shared, outputs, True, None, instant=True), check=True)
        present = set(monitor_names())
        for name, path in sorted(overrides.items()):
            if name in present:
                subprocess.run(awww_command(path, [name], True, None, instant=True), check=True)
        return
    if args.clear_output:
        name = args.clear_output
        overrides.pop(name, None)
        save_overrides(cache, overrides)
        if shared is not None:
            subprocess.run(awww_command(shared, [name], args.reduce_motion, args.transition_origin), check=True)
            run_hook("wallpaper-set", str(shared), name)
        print(f"matugen: {name} follows the shared wallpaper again")
        return
    if args.wallpaper is None:
        raise ValueError("--output needs a wallpaper")
    wall = args.wallpaper.expanduser().resolve(strict=True)
    if not wall.is_file():
        raise ValueError(f"Wallpaper is not a file: {wall}")
    subprocess.run(awww_command(wall, [args.output], args.reduce_motion, args.transition_origin), check=True)
    if args.isla_feedback:
        print("ISLA_WALLPAPER_HANDOFF", flush=True)
    overrides[args.output] = str(wall)
    save_overrides(cache, overrides)
    run_hook("wallpaper-set", str(wall), args.output)
    print(f"matugen: {args.output} shows {wall}")
    if args.isla_feedback and not args.reduce_motion:
        time.sleep(1.45)


def published_theme(cache):
    """The theme of the palette that is live now: a fixed theme ID, or dynamic."""
    try:
        return json.loads((cache / "current/palette.json").read_text()).get("theme") or "dynamic"
    except (OSError, ValueError, AttributeError):
        return ""


def run_hook(event, *args):
    """Start the user's hook for this event (~/.config/azog/hooks); it never blocks or fails the apply."""
    runner = Path(__file__).resolve().parents[3] / "bar/scripts/azog-hook"
    if not runner.is_file():
        runner = shutil.which("azog-hook")
    if not runner:
        return
    try:
        subprocess.run([str(runner), event, *args], check=False, timeout=5,
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wallpaper", nargs="?", type=Path)
    parser.add_argument("--seed", action="store_true", help="Publish colors without changing the live wallpaper or reloading clients")
    parser.add_argument("--refresh", action="store_true", help="Regenerate the current wallpaper without a transition")
    parser.add_argument("--reduce-motion", action="store_true", help="Change wallpaper without spatial animation")
    parser.add_argument("--transition-origin", type=transition_origin, default=os.environ.get("ISLA_WALLPAPER_ORIGIN"),
                        help="Normalized x,y transition origin measured from the top-left")
    parser.add_argument("--isla-feedback", action="store_true", help="Coordinate wallpaper apply with Isla feedback")
    parser.add_argument("--mode", choices=("dark", "light"), help="Override the desktop color scheme for this generation")
    parser.add_argument("--theme", default=os.environ.get("ISLA_THEME_MODE"),
                        help="Use a fixed theme ID, or dynamic to use Matugen")
    parser.add_argument("--fallback-wallpaper", type=Path, help="Wallpaper for a refresh with no current image")
    monitor = parser.add_mutually_exclusive_group()
    monitor.add_argument("--output", metavar="MONITOR",
                         help="Show the wallpaper on this monitor only; the palette keeps following the shared one")
    monitor.add_argument("--clear-output", metavar="MONITOR", help="Return this monitor to the shared wallpaper")
    monitor.add_argument("--restore", action="store_true",
                         help="Paint the shared wallpaper and each monitor's own again, without a transition")
    args = parser.parse_args()
    config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    cache_home = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    cache = cache_home / "matugen"
    cache.mkdir(parents=True, exist_ok=True)
    with (cache / "apply.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if args.output or args.clear_output or args.restore:
            apply_monitor(args, cache)
            return
        theme = args.theme or configured_theme(config_home)
        fixed = theme != "dynamic"
        if args.wallpaper is None and args.theme is not None:
            args.refresh = True
        wallpaper = args.wallpaper
        if wallpaper is None and args.refresh:
            marker = cache / "current-wallpaper"
            if marker.is_file():
                wallpaper = marker
            elif not fixed and args.fallback_wallpaper is not None:
                wallpaper = args.fallback_wallpaper
            elif not fixed:
                raise ValueError("No current Matugen wallpaper to refresh")
        if wallpaper is None and not (fixed and args.refresh):
            parser.error("wallpaper is required unless --refresh uses the current wallpaper")
        wall = wallpaper.expanduser().resolve(strict=True) if wallpaper is not None else None
        if wall is not None and not wall.is_file():
            raise ValueError(f"Wallpaper is not a file: {wall}")
        config_dir = Path(__file__).resolve().parent
        entries = load_manifest(config_dir)
        reused = None
        if fixed and not args.refresh:
            try:
                published = json.loads((cache / "current/palette.json").read_text())
                if published.get("theme") == theme and all((cache / "current" / target).is_file() for _, target in entries):
                    reused = published
            except (OSError, ValueError, AttributeError):
                pass
        if not reused:
            gtk_settings_paths(config_home)
        generations = cache / "generations"
        generations.mkdir(exist_ok=True)
        generation = Path(tempfile.mkdtemp(prefix="gen-", dir=generations))
        old_current = os.readlink(cache / "current") if (cache / "current").is_symlink() else None
        previous_theme = published_theme(cache)
        committed = False
        wallpaper_changed = False
        transition_end = 0
        try:
            if reused:
                # Only metadata changes on a wallpaper switch within the same fixed theme.
                palette = reused
                for _, target in entries:
                    output = generation / target
                    output.parent.mkdir(parents=True, exist_ok=True)
                    os.link(cache / "current" / target, output)
            elif fixed:
                mode, colors, base16, terminal = fixed_palette(theme)
                render_fixed(entries, generation, colors, base16)
                palette = dict(version=1, generator="matugen", mode=mode, theme=theme,
                               dynamicMode=desktop_mode(cache), colors=colors,
                               schemes={mode: colors}, terminal=terminal)
            else:
                mode = args.mode or desktop_mode(cache)
                binary = shutil.which("matugen")
                if not binary:
                    raise RuntimeError("matugen executable is unavailable")
                config = generation / "runtime.toml"
                write_config(config)
                # JSON output and native template rendering happen in this invocation.
                raw = json.loads(run_matugen(binary, config, wall, mode, True))
                schemes, _ = normalize_dump(raw, mode)
                schemes = {branch: guard_scheme(scheme) for branch, scheme in schemes.items()}
                base16 = {name: (entry[mode] if isinstance(entry, dict) and mode in entry else entry)
                          for name, entry in raw["base16"].items()}
                base16 = guard_base16(schemes[mode], {name: color(entry, f"base16.{name}")
                                                      for name, entry in base16.items()})
                _, terminal = normalize_dump(dict(colors=schemes, base16=base16), mode)
                # Templates render from the guarded values, not Matugen's raw ones.
                render_fixed(entries, generation, schemes[mode], base16)
                palette = dict(version=1, generator="matugen", mode=mode,
                               wallpaper=str(wall), colors=schemes[mode], schemes=schemes, terminal=terminal)
            palette["wallpaper"] = str(wall) if wall is not None else ""
            (generation / "palette.json").write_text(
                json.dumps(palette, indent=2) + "\n", encoding="utf-8")
            if wall is not None:
                (generation / "wallpaper").symlink_to(wall)
            (generation / "wallpaper.txt").write_text(palette["wallpaper"] + "\n", encoding="utf-8")
            for _, target in entries:
                if not (generation / target).is_file():
                    raise RuntimeError(f"Matugen did not render {target}")
            # Validate every public destination before changing the live wallpaper.
            publish_links(cache, entries, create=False)
            if not args.seed and not args.refresh:
                # A monitor with its own wallpaper keeps it; the rest take the shared one.
                outputs = shared_outputs(load_overrides(cache))
                if outputs != []:
                    subprocess.run(awww_command(wall, outputs, args.reduce_motion, args.transition_origin), check=True)
                wallpaper_changed = True
                if args.isla_feedback:
                    print("ISLA_WALLPAPER_HANDOFF", flush=True)
                if args.isla_feedback and not args.reduce_motion:
                    transition_end = time.monotonic() + 1.45
            publish_links(cache, entries)
            replace_symlink(cache / "current", Path("generations") / generation.name)
            committed = True
        except Exception as error:
            if not committed and (cache / "current").is_symlink() and os.readlink(cache / "current") != old_current:
                if old_current is None:
                    (cache / "current").unlink()
                else:
                    replace_symlink(cache / "current", old_current)
            shutil.rmtree(generation, ignore_errors=True)
            if wallpaper_changed:
                raise WallpaperAppliedError(str(error)) from error
            raise
        print(f"matugen: published {palette['mode']} palette for {wall}")
        try:
            if not reused:
                sync_gtk_mode(config_home, palette["mode"])
        except (OSError, RuntimeError) as error:
            raise PaletteReloadError(f"GTK appearance synchronization failed: {error}") from error
        if not args.seed and not (reload_isla(config_home) if reused else reload_clients(config_home)):
            raise PaletteReloadError("running Isla kept its previous palette")
        if not args.seed:
            if wallpaper_changed:
                run_hook("wallpaper-set", str(wall))
            if (palette.get("theme") or "dynamic") != previous_theme:
                run_hook("theme-set", palette.get("theme") or "dynamic")
        if transition_end:
            time.sleep(max(0, transition_end - time.monotonic()))


if __name__ == "__main__":
    try:
        main()
    except WallpaperAppliedError as error:
        print(f"matugen: wallpaper changed but palette generation failed: {error}", file=sys.stderr)
        sys.exit(3)
    except PaletteReloadError as error:
        print(f"matugen: palette published but live reload failed: {error}", file=sys.stderr)
        sys.exit(3)
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError, KeyError, TypeError, json.JSONDecodeError) as error:
        print(f"matugen: {error}", file=sys.stderr)
        sys.exit(1)
