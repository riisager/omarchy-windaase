"""Native idle screen dimming support via omarchy-hw-display and brightnessctl."""

import fnmatch
import json
import os
import re
import subprocess
import sys

from .common import atomic_write, config_lock, state_omarchy_dir, update_windaase_json

DIM_STATE_FILENAME = "omarchy-windaase-dim.json"
MAX_IDLE_DIM_MINUTES = 60
DEFAULT_DIM_PERCENT = 15.0
MIN_DIM_PERCENT = 5.0

_SAFE_DEV_RE = re.compile(r"^[A-Za-z0-9_.:-]+$")
_PREFERRED_BACKLIGHT_PATTERNS = (
    "gmux_backlight",
    "amdgpu_bl*",
    "intel_backlight",
    "acpi_video*",
)


def normalize_idle_dim_minutes(raw):
    if isinstance(raw, bool):
        raise ValueError(f"Expected integer minutes (0..{MAX_IDLE_DIM_MINUTES}), got boolean")
    if isinstance(raw, int):
        val = raw
    elif isinstance(raw, str) and re.fullmatch(r"\d+", raw.strip()):
        val = int(raw.strip(), 10)
    else:
        raise ValueError(f"Invalid idle dim minutes: {raw!r} (expected 0..{MAX_IDLE_DIM_MINUTES})")
    if val < 0 or val > MAX_IDLE_DIM_MINUTES:
        raise ValueError(f"Idle dim minutes must be between 0 and {MAX_IDLE_DIM_MINUTES}, got {val}")
    return val


def dim_state_path(home_dir=None, runtime_dir=None, cache_home=None):
    rt = runtime_dir if runtime_dir is not None else ("" if home_dir else os.environ.get("XDG_RUNTIME_DIR", ""))
    if rt:
        base = os.path.abspath(os.path.expanduser(rt))
    else:
        ch = cache_home if cache_home is not None else ("" if home_dir else os.environ.get("XDG_CACHE_HOME", ""))
        if ch:
            base = os.path.abspath(os.path.expanduser(ch))
        else:
            home = os.path.abspath(os.path.expanduser(home_dir)) if home_dir else os.path.expanduser("~")
            base = os.path.join(home, ".cache")
    return os.path.join(base, DIM_STATE_FILENAME)


def stay_awake_path(home_dir=None, state_home=None):
    return os.path.join(state_omarchy_dir(home_dir=home_dir, state_home=state_home), "indicators", "stay-awake")


def is_stay_awake(home_dir=None, state_home=None):
    return os.path.exists(stay_awake_path(home_dir=home_dir, state_home=state_home))


def detect_backlight_device(backlight_dir=None):
    if backlight_dir is None:
        try:
            res = subprocess.run(
                ["omarchy-hw-display"],
                capture_output=True,
                text=True,
                check=False,
                timeout=3,
            )
            if res.returncode == 0:
                candidate = (res.stdout or "").strip()
                if candidate and _SAFE_DEV_RE.fullmatch(candidate) and candidate != "appletb_backlight":
                    return candidate
        except (OSError, subprocess.TimeoutExpired):
            pass

    bdir = backlight_dir or os.environ.get("OMARCHY_BACKLIGHT_PATH") or "/sys/class/backlight"
    if not os.path.isdir(bdir):
        return None

    try:
        entries = sorted(os.listdir(bdir))
    except OSError:
        return None

    usable = [
        name
        for name in entries
        if name and not name.startswith(".") and "/" not in name and name != "appletb_backlight"
        and _SAFE_DEV_RE.fullmatch(name)
    ]
    if not usable:
        return None

    for pattern in _PREFERRED_BACKLIGHT_PATTERNS:
        for name in usable:
            if fnmatch.fnmatchcase(name, pattern):
                return name
    return usable[0]


def parse_brightnessctl_machine(stdout):
    if not stdout:
        return None
    for line in str(stdout).splitlines():
        parts = [p.strip() for p in line.strip().split(",")]
        if len(parts) < 5:
            continue
        try:
            current = int(parts[2], 10)
            maximum = int(parts[4], 10)
        except ValueError:
            continue
        if maximum > 0 and current >= 0:
            return (current, maximum)
    return None


def read_backlight_level(device):
    if not device or not _SAFE_DEV_RE.fullmatch(device):
        return None
    try:
        res = subprocess.run(
            ["brightnessctl", "-d", device, "-m"],
            capture_output=True,
            text=True,
            check=False,
            timeout=3,
        )
        if res.returncode != 0:
            return None
        return parse_brightnessctl_machine(res.stdout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def set_backlight_level(device, raw_value):
    if not device or not _SAFE_DEV_RE.fullmatch(device):
        return False
    val = int(raw_value)
    if val < 1:
        return False
    try:
        res = subprocess.run(
            ["brightnessctl", "-d", device, "set", str(val)],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
        return res.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def compute_dim_target(current, maximum):
    if maximum <= 0 or current <= 0:
        return None
    pct = (current * 100.0) / maximum
    if pct <= MIN_DIM_PERCENT:
        return None
    target_pct = max(MIN_DIM_PERCENT, pct * 0.5) if pct <= 20.0 else DEFAULT_DIM_PERCENT
    target = max(1, int(round(maximum * target_pct / 100.0)))
    if target >= current:
        return None
    return target


def dim_display(home_dir=None, state_home=None, runtime_dir=None, cache_home=None, backlight_dir=None):
    with config_lock(home_dir=home_dir):
        if is_stay_awake(home_dir=home_dir, state_home=state_home):
            return {"status": "stay-awake"}

        sp = dim_state_path(home_dir=home_dir, runtime_dir=runtime_dir, cache_home=cache_home)
        if os.path.islink(sp):
            raise ValueError(f"Refusing to follow symlink at {sp}")
        if os.path.isfile(sp):
            return {"status": "already-dimmed"}

        device = detect_backlight_device(backlight_dir=backlight_dir)
        if not device:
            return {"status": "unsupported"}

        level = read_backlight_level(device)
        if not level:
            return {"status": "unsupported"}

        curr, maximum = level
        target = compute_dim_target(curr, maximum)
        if target is None:
            return {"status": "skipped", "device": device}

        payload = {"device": device, "saved": curr, "dimmed": target, "max": maximum}
        atomic_write(sp, json.dumps(payload, separators=(",", ":")) + "\n", mode=0o600)
        if not set_backlight_level(device, target):
            try:
                os.unlink(sp)
            except OSError:
                pass
            return {"status": "failed", "device": device}

        return {"status": "dimmed", "device": device, "saved": curr, "dimmed": target}


def restore_display(home_dir=None, runtime_dir=None, cache_home=None):
    with config_lock(home_dir=home_dir):
        sp = dim_state_path(home_dir=home_dir, runtime_dir=runtime_dir, cache_home=cache_home)
        if os.path.islink(sp):
            raise ValueError(f"Refusing to follow symlink at {sp}")
        if not os.path.isfile(sp):
            return {"status": "noop"}

        data = None
        try:
            with open(sp, "r", encoding="utf-8") as handle:
                data = json.load(handle)
        except (OSError, ValueError):
            data = None
        finally:
            try:
                os.unlink(sp)
            except OSError:
                pass

        if not isinstance(data, dict):
            return {"status": "noop"}

        device = data.get("device")
        saved = data.get("saved")
        if (
            not isinstance(device, str)
            or not _SAFE_DEV_RE.fullmatch(device)
            or isinstance(saved, bool)
            or not isinstance(saved, int)
            or saved <= 0
        ):
            return {"status": "noop"}

        level = read_backlight_level(device)
        if level and level[0] >= saved:
            return {"status": "kept", "device": device, "current": level[0]}

        set_backlight_level(device, saved)
        return {"status": "restored", "device": device, "saved": saved}


def idle_dim_status(home_dir=None, runtime_dir=None, cache_home=None, backlight_dir=None):
    device = detect_backlight_device(backlight_dir=backlight_dir)
    sp = dim_state_path(home_dir=home_dir, runtime_dir=runtime_dir, cache_home=cache_home)
    saved_state = None
    if not os.path.islink(sp) and os.path.isfile(sp):
        try:
            with open(sp, "r", encoding="utf-8") as handle:
                loaded = json.load(handle)
            if isinstance(loaded, dict):
                saved_state = loaded
        except (OSError, ValueError):
            saved_state = None
    return {
        "supported": bool(device),
        "device": device,
        "dimmed": bool(saved_state),
        "saved": saved_state.get("saved") if saved_state else None,
    }


def cmd_idle_dim_minutes(args):
    if len(args) != 1:
        raise ValueError(f"Expected <0..{MAX_IDLE_DIM_MINUTES}> for idle-dim-minutes")
    minutes = normalize_idle_dim_minutes(args[0])

    def _apply(data):
        if minutes > 0:
            data["idle_dim_minutes"] = minutes
        else:
            data.pop("idle_dim_minutes", None)

    update_windaase_json(_apply)

    if minutes == 0:
        restore_display()


def cmd_idle_dim(args):
    if len(args) != 1 or args[0] not in ("dim", "restore", "status"):
        raise ValueError("Expected 'dim', 'restore', or 'status' for idle-dim")
    action = args[0]
    if action == "dim":
        res = dim_display()
    elif action == "restore":
        res = restore_display()
    else:
        res = idle_dim_status()
    sys.stdout.write(json.dumps(res, separators=(",", ":"), ensure_ascii=False) + "\n")
