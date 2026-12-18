"""Portal FileChooser configuration helper (Folio vs. GTK) for Omarchy-windåse."""

import os
import subprocess
import sys

from .common import atomic_write, config_lock, is_live_user_home

_FILE_CHOOSER_KEY = "org.freedesktop.impl.portal.FileChooser"
_DEFAULT_PORTAL_TEMPLATE = """[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser={value}
org.freedesktop.impl.portal.Secret=gnome-keyring
"""


def portal_config_path(home_dir=None, config_home=None):
    """Return path to hyprland-portals.conf for the active or target user config."""
    if config_home:
        base = os.path.abspath(os.path.expanduser(config_home))
    elif home_dir is None and os.environ.get("XDG_CONFIG_HOME"):
        base = os.path.abspath(os.path.expanduser(os.environ["XDG_CONFIG_HOME"]))
    else:
        home = os.path.abspath(os.path.expanduser(home_dir or "~"))
        base = os.path.join(home, ".config")
    return os.path.join(base, "xdg-desktop-portal", "hyprland-portals.conf")


def _parse_section_header(stripped_line):
    if stripped_line.startswith("[") and stripped_line.endswith("]"):
        return stripped_line[1:-1].strip().lower()
    return None


def _is_file_chooser_assignment(stripped_line):
    if "=" not in stripped_line or stripped_line.startswith(("#", ";")):
        return False
    key, _ = stripped_line.split("=", 1)
    return key.strip() == _FILE_CHOOSER_KEY


def parse_file_chooser(content):
    """Return 'folio', 'gtk', or 'custom' from hyprland-portals.conf content."""
    if not content:
        return "gtk"
    section = ""
    for raw_line in str(content).splitlines():
        stripped = raw_line.strip()
        if not stripped or stripped.startswith(("#", ";")):
            continue
        header = _parse_section_header(stripped)
        if header is not None:
            section = header
            continue
        if section == "preferred" and _is_file_chooser_assignment(stripped):
            _, raw_val = stripped.split("=", 1)
            for token in raw_val.split(";"):
                first = token.strip().lower()
                if not first:
                    continue
                if first in ("folio", "gtk"):
                    return first
                return "custom"
            return "gtk"
    return "gtk"


def set_file_chooser_content(content, choice):
    """Return updated hyprland-portals.conf text for choice ('folio' or 'gtk')."""
    if choice not in ("folio", "gtk"):
        raise ValueError(f"Expected 'folio' or 'gtk' for file-chooser, got {choice!r}")

    value = "folio;gtk" if choice == "folio" else "gtk"
    entry = f"{_FILE_CHOOSER_KEY}={value}"

    if not content or not str(content).strip():
        return _DEFAULT_PORTAL_TEMPLATE.format(value=value)

    lines = str(content).splitlines()
    out = []
    section = ""
    saw_preferred = False
    preferred_idx = -1
    wrote_entry = False

    for line in lines:
        stripped = line.strip()
        header = None if (not stripped or stripped.startswith(("#", ";"))) else _parse_section_header(stripped)
        if header is not None:
            section = header
            out.append(line)
            if section == "preferred" and not saw_preferred:
                saw_preferred = True
                preferred_idx = len(out) - 1
            continue

        if section == "preferred" and _is_file_chooser_assignment(stripped):
            if not wrote_entry:
                out.append(entry)
                wrote_entry = True
            continue

        out.append(line)

    if saw_preferred and not wrote_entry:
        out.insert(preferred_idx + 1, entry)
    elif not saw_preferred:
        while out and out[-1] == "":
            out.pop()
        if out:
            out.append("")
        out.append("[preferred]")
        out.append(entry)

    return "\n".join(out) + "\n"


def restart_xdg_desktop_portal():
    """Restart xdg-desktop-portal.service if currently active."""
    try:
        active = subprocess.run(
            ["systemctl", "--user", "is-active", "--quiet", "xdg-desktop-portal.service"],
            check=False,
            timeout=5,
        )
        if active.returncode == 0:
            subprocess.run(
                ["systemctl", "--user", "restart", "xdg-desktop-portal.service"],
                check=False,
                timeout=10,
            )
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired):
        pass


def cmd_file_chooser(args):
    """CLI handler for `windaase-config.py file-chooser [--no-restart] <folio|gtk|status>`."""
    no_restart = False
    actions = []
    for arg in args:
        if arg == "--no-restart":
            no_restart = True
        elif arg in ("folio", "gtk", "status"):
            actions.append(arg)
        else:
            raise ValueError(f"Invalid argument for file-chooser: {arg}")

    if len(actions) != 1:
        raise ValueError("Expected 'folio', 'gtk', or 'status' for file-chooser")

    action = actions[0]
    dest = portal_config_path()

    if action == "status":
        raw = ""
        if os.path.isfile(dest):
            try:
                with open(dest, "r", encoding="utf-8", errors="ignore") as handle:
                    raw = handle.read()
            except OSError:
                raw = ""
        sys.stdout.write(f"{parse_file_chooser(raw)}\n")
        return

    with config_lock():
        if os.path.islink(dest):
            raise ValueError(f"Refusing to overwrite symlink at {dest}")
        if os.path.lexists(dest) and not os.path.isfile(dest):
            raise ValueError(f"Refusing to overwrite non-file entry at {dest}")

        existing = ""
        if os.path.isfile(dest):
            with open(dest, "r", encoding="utf-8") as handle:
                existing = handle.read()

        updated = set_file_chooser_content(existing, action)
        atomic_write(dest, updated, mode=0o644)

    if not no_restart and is_live_user_home("WINDASE_SKIP_PORTAL_RESTART"):
        restart_xdg_desktop_portal()
