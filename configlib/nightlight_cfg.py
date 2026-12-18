"""Night light (hyprsunset color temperature & gamma) helper for Omarchy-windåse."""

import json
import os
import re
import subprocess
import sys
import time

from .common import atomic_write, is_live_user_home, omarchy_dir, update_windaase_json

MIN_TEMP = 1800
MAX_TEMP = 6500
IDENTITY_TEMP = 6000
OFF_TEMP = 6500
MIN_GAMMA = 50
MAX_GAMMA = 100


def _parse_int(raw, label):
    if isinstance(raw, bool):
        raise ValueError(f"Invalid {label}: {raw!r}")
    if isinstance(raw, int):
        return raw
    if isinstance(raw, float) and raw.is_integer():
        return int(raw)
    if isinstance(raw, str):
        trimmed = raw.strip()
        if re.fullmatch(r"-?\d+", trimmed):
            return int(trimmed, 10)
    raise ValueError(f"Invalid {label}: {raw!r}")


def normalize_nightlight_temp(raw):
    """Return 0 for off/identity or clamped 1800..5900K for active nightlight."""
    if isinstance(raw, str) and raw.strip().lower() == "off":
        return 0
    val = _parse_int(raw, "nightlight temperature")
    if val < 0 or val > 20000:
        raise ValueError(f"Nightlight temperature out of range: {val}")
    if val == 0 or val >= IDENTITY_TEMP:
        return 0
    return max(MIN_TEMP, min(5900, val))


def normalize_nightlight_gamma(raw):
    """Return validated gamma percentage in 50..100."""
    val = _parse_int(raw, "nightlight gamma")
    if val < MIN_GAMMA or val > MAX_GAMMA:
        raise ValueError(f"Nightlight gamma must be between {MIN_GAMMA} and {MAX_GAMMA}, got {val}")
    return val


def parse_hyprsunset_number(output):
    """Extract first integer from hyprctl hyprsunset output, or None."""
    if output is None:
        return None
    m = re.search(r"\b(\d+)\b", str(output))
    return int(m.group(1), 10) if m else None


def nightlight_session_marker_path():
    """Return per-boot/runtime marker path for one-time session restore."""
    base = (
        os.environ.get("XDG_RUNTIME_DIR")
        or os.environ.get("XDG_CACHE_HOME")
        or os.path.join(os.path.expanduser("~"), ".cache")
    )
    return os.path.join(base, "omarchy-windaase-nightlight-applied")


def _is_live_hyprsunset_session():
    return bool(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")) and is_live_user_home(
        "WINDASE_SKIP_HYPRSUNSET"
    )


def _run_hyprctl_hyprsunset(*subargs, timeout=3):
    try:
        return subprocess.run(
            ["hyprctl", "hyprsunset", *subargs],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired):
        return None


def _hyprsunset_running():
    try:
        res = subprocess.run(
            ["pgrep", "-x", "hyprsunset"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
            check=False,
        )
        return res.returncode == 0
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired):
        return False


def query_nightlight_status():
    """Return current live nightlight status dict {enabled, temperature, gamma}."""
    res_t = _run_hyprctl_hyprsunset("temperature")
    res_g = _run_hyprctl_hyprsunset("gamma")
    temp = parse_hyprsunset_number(res_t.stdout) if (res_t and res_t.returncode == 0) else None
    gamma = parse_hyprsunset_number(res_g.stdout) if (res_g and res_g.returncode == 0) else None

    enabled = temp is not None and temp < IDENTITY_TEMP
    effective_temp = temp if enabled else OFF_TEMP
    effective_gamma = max(MIN_GAMMA, min(MAX_GAMMA, gamma)) if (enabled and gamma is not None) else MAX_GAMMA
    return {
        "enabled": enabled,
        "temperature": effective_temp,
        "gamma": effective_gamma,
    }


def apply_nightlight_live(temp, gamma):
    """Apply live temperature and gamma via hyprsunset and refresh Omarchy indicator."""
    if temp == 0:
        if _hyprsunset_running():
            _run_hyprctl_hyprsunset("temperature", str(OFF_TEMP))
            _run_hyprctl_hyprsunset("gamma", str(MAX_GAMMA))
            _run_hyprctl_hyprsunset("identity")
    else:
        started = False
        if not _hyprsunset_running():
            try:
                subprocess.Popen(
                    ["hyprsunset"],
                    start_new_session=True,
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                started = True
            except (FileNotFoundError, OSError):
                started = False

        for _ in range(10):
            _run_hyprctl_hyprsunset("temperature", str(temp))
            probe = _run_hyprctl_hyprsunset("temperature")
            current = parse_hyprsunset_number(probe.stdout) if (probe and probe.returncode == 0) else None
            if not started and current == temp:
                break
            time.sleep(0.2)
            probe = _run_hyprctl_hyprsunset("temperature")
            current = parse_hyprsunset_number(probe.stdout) if (probe and probe.returncode == 0) else None
            if current == temp:
                break

        _run_hyprctl_hyprsunset("gamma", str(gamma))

    try:
        subprocess.run(
            ["omarchy-shell", "-q", "nightlight", "refresh"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
            check=False,
        )
    except (FileNotFoundError, OSError, subprocess.TimeoutExpired):
        pass


def _touch_marker(path):
    try:
        atomic_write(path, "applied\n", mode=0o644)
    except OSError:
        pass


def cmd_nightlight(args):
    """CLI handler for `windaase-config.py nightlight <status|set|restore-session>`."""
    if not args:
        raise ValueError("Usage: nightlight <status|set|restore-session> ...")

    sub = args[0]
    rest = args[1:]

    if sub == "status":
        if rest:
            raise ValueError("nightlight status accepts no extra arguments")
        sys.stdout.write(json.dumps(query_nightlight_status()) + "\n")
        return

    if sub == "set":
        no_apply = False
        positional = []
        for arg in rest:
            if arg == "--no-apply":
                no_apply = True
            else:
                positional.append(arg)
        if len(positional) not in (1, 2):
            raise ValueError("Usage: nightlight set <temp|off> [gamma] [--no-apply]")
        temp = normalize_nightlight_temp(positional[0])
        gamma = MAX_GAMMA if temp == 0 else (
            normalize_nightlight_gamma(positional[1]) if len(positional) == 2 else MAX_GAMMA
        )

        def _mut(data):
            data["nightlight_temp"] = temp
            data["nightlight_gamma"] = gamma

        update_windaase_json(_mut)
        _touch_marker(nightlight_session_marker_path())
        if not no_apply and _is_live_hyprsunset_session():
            apply_nightlight_live(temp, gamma)
        return

    if sub == "restore-session":
        if rest:
            raise ValueError("nightlight restore-session accepts no extra arguments")
        marker = nightlight_session_marker_path()
        if os.path.exists(marker):
            return
        _touch_marker(marker)

        cfg_path = os.path.join(omarchy_dir(), "windaase.json")
        if os.path.islink(cfg_path) or not os.path.isfile(cfg_path):
            return
        try:
            with open(cfg_path, "r", encoding="utf-8") as handle:
                data = json.load(handle)
        except (OSError, ValueError):
            return
        if not isinstance(data, dict) or "nightlight_temp" not in data:
            return
        try:
            temp = normalize_nightlight_temp(data["nightlight_temp"])
            gamma = MAX_GAMMA if temp == 0 else normalize_nightlight_gamma(data.get("nightlight_gamma", MAX_GAMMA))
        except ValueError:
            return
        if temp > 0 and _is_live_hyprsunset_session():
            apply_nightlight_live(temp, gamma)
        return

    raise ValueError(f"Unknown nightlight subcommand: {sub}")
