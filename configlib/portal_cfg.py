"""Portal FileChooser configuration helper (Folio vs. GTK) for Omarchy-windåse."""

import os
import re
import subprocess
import sys

from .common import atomic_write, config_lock, is_live_user_home

_FILE_CHOOSER_KEY = "org.freedesktop.impl.portal.FileChooser"
_SAFE_DESKTOP_RE = re.compile(r"^[a-z0-9._-]+$")


def _xdg_home(home_dir, override, env_name, fallback_rel):
    if override:
        return os.path.abspath(os.path.expanduser(override))
    if home_dir is None:
        val = os.environ.get(env_name, "")
        if val and os.path.isabs(val):
            return os.path.abspath(val)
    home = os.path.abspath(os.path.expanduser(home_dir or "~"))
    return os.path.join(home, fallback_rel)


def _xdg_config_home(home_dir=None, config_home=None):
    return _xdg_home(home_dir, config_home, "XDG_CONFIG_HOME", ".config")


def _xdg_data_home(home_dir=None, data_home=None):
    return _xdg_home(home_dir, data_home, "XDG_DATA_HOME", os.path.join(".local", "share"))


def portal_config_path(home_dir=None, config_home=None):
    """Return path to hyprland-portals.conf for the active or target user config."""
    return os.path.join(
        _xdg_config_home(home_dir=home_dir, config_home=config_home),
        "xdg-desktop-portal",
        "hyprland-portals.conf",
    )


def _split_xdg_dirs(dirs_arg, env_name, default_dirs):
    if dirs_arg is not None:
        return [os.path.abspath(os.path.expanduser(d)) for d in dirs_arg if d]
    raw = os.environ.get(env_name, "")
    dirs = [os.path.abspath(d) for d in raw.split(":") if d and os.path.isabs(d)]
    return dirs if dirs else list(default_dirs)


def _resolve_desktops(desktops=None):
    if desktops is not None:
        raw_items = list(desktops)
    else:
        raw_items = os.environ.get("XDG_CURRENT_DESKTOP", "").split(":")
    out = []
    seen = set()
    for item in raw_items:
        token = str(item or "").strip().lower()
        if token and token not in seen and _SAFE_DESKTOP_RE.fullmatch(token):
            seen.add(token)
            out.append(token)
    return out if out else ["hyprland"]


def effective_portal_candidates(
    home_dir=None,
    config_home=None,
    data_home=None,
    config_dirs=None,
    data_dirs=None,
    sysconf_dir="/etc",
    sysdata_dir="/usr/share",
    desktops=None,
):
    """Yield portals.conf candidate paths following portals.conf(5) precedence."""
    base_dirs = [_xdg_config_home(home_dir=home_dir, config_home=config_home)]
    base_dirs.extend(_split_xdg_dirs(config_dirs, "XDG_CONFIG_DIRS", ["/etc/xdg"]))
    if sysconf_dir:
        base_dirs.append(os.path.abspath(os.path.expanduser(sysconf_dir)))
    base_dirs.append(_xdg_data_home(home_dir=home_dir, data_home=data_home))
    base_dirs.extend(_split_xdg_dirs(data_dirs, "XDG_DATA_DIRS", ["/usr/local/share", "/usr/share"]))
    if sysdata_dir:
        base_dirs.append(os.path.abspath(os.path.expanduser(sysdata_dir)))

    desktop_names = _resolve_desktops(desktops)
    filenames = [f"{name}-portals.conf" for name in desktop_names] + ["portals.conf"]
    seen = set()

    for base in base_dirs:
        portal_dir = os.path.join(base, "xdg-desktop-portal")
        for fname in filenames:
            cand = os.path.join(portal_dir, fname)
            if cand not in seen:
                seen.add(cand)
                yield cand


def read_effective_portal_config(
    home_dir=None,
    config_home=None,
    data_home=None,
    config_dirs=None,
    data_dirs=None,
    sysconf_dir="/etc",
    sysdata_dir="/usr/share",
    desktops=None,
):
    """Return contents of the first existing effective portals.conf file, or ''."""
    for cand in effective_portal_candidates(
        home_dir=home_dir,
        config_home=config_home,
        data_home=data_home,
        config_dirs=config_dirs,
        data_dirs=data_dirs,
        sysconf_dir=sysconf_dir,
        sysdata_dir=sysdata_dir,
        desktops=desktops,
    ):
        if os.path.isfile(cand):
            try:
                with open(cand, "r", encoding="utf-8", errors="ignore") as handle:
                    return handle.read()
            except OSError:
                continue
    return ""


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
        return f"[preferred]\n{entry}\n"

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
        raw = read_effective_portal_config()
        sys.stdout.write(f"{parse_file_chooser(raw)}\n")
        return

    with config_lock():
        if os.path.islink(dest):
            raise ValueError(f"Refusing to overwrite symlink at {dest}")
        if os.path.lexists(dest) and not os.path.isfile(dest):
            raise ValueError(f"Refusing to overwrite non-file entry at {dest}")

        if os.path.isfile(dest):
            with open(dest, "r", encoding="utf-8") as handle:
                existing = handle.read()
        else:
            existing = read_effective_portal_config()

        updated = set_file_chooser_content(existing, action)
        atomic_write(dest, updated, mode=0o644)

    if not no_restart and is_live_user_home("WINDASE_SKIP_PORTAL_RESTART"):
        restart_xdg_desktop_portal()
