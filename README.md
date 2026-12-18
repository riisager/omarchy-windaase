<div align="center">

# Omarchy-windåse

**Familiar Windows 11 desktop ergonomics for Omarchy 4.5 - zero bloat, zero core-file edits.**

*("Windåse" is Danish wordplay for Windows - literally "wind-can".)*

[![Omarchy 4.5](https://img.shields.io/badge/Omarchy-4.5-111111?style=for-the-badge)](https://omarchy.org)
[![Omarchy Marketplace](https://img.shields.io/badge/Omarchy_Marketplace-riisager.windaase-0ea5e9?style=for-the-badge)](https://plugins.omarchy.org/plugin.html?id=riisager.windaase)
[![Hyprland + Quickshell](https://img.shields.io/badge/Hyprland_%2B_Quickshell-Plugin_%2B_Lua-2563eb?style=for-the-badge)](#architecture)
[![i18n 50 Locales + RTL](https://img.shields.io/badge/i18n-50_Locales_%2B_RTL-10b981?style=for-the-badge)](#all-50-omarchy-locales-with-rtl)
[![Zero System Edits](https://img.shields.io/badge/%2Fusr%2Fshare%2Fomarchy-0_Edits-8b5cf6?style=for-the-badge)](#why-omarchy-windåse)
[![License: MIT](https://img.shields.io/badge/License-MIT-f59e0b?style=for-the-badge)](LICENSE)

[Features](#features) · [Quick Start](#quick-start) · [Shortcuts](#shortcuts) · [Configuration](#configuration) · [Architecture](#architecture) · [Uninstall](#uninstall)

<br>

![Omarchy-windåse Snap Layouts overlay and in-bar taskbar](docs/screenshots/snap-layouts.png)

*Windows 11 Snap Layouts overlay with live drop-zone preview and the 40 px in-bar taskbar on Omarchy 4.5.*

</div>

---

## Why Omarchy-windåse?

If you like Hyprland and Omarchy's speed, aesthetic, and keyboard workflow - yet sometimes just want a floating Windows 11-style taskbar, drag-to-snap zone cards, and clean overlapping windows - **Omarchy-windåse** adds all of it without fighting the distro:

- **One bar, full vertical space** - Pinned and running apps live directly inside the Omarchy bar instead of a separate dock stealing screen height.
- **Zero fork, zero `/usr/share/omarchy/` edits** - Installed purely in `~/.config/omarchy/` and `~/.config/hypr/`, surviving every Omarchy package update and theme switch cleanly.
- **Zero bloat & 0% idle CPU** - Native Quickshell QML + event-driven Hyprland Lua. No polling loops when windows are still, no Electron, no extra background daemons.

---

## Features

### In-Bar Taskbar & 3×3 Apps Launcher
- **Pinned + active windows right inside the bar** (`BarWidget.qml`) alongside Omarchy's own 3×3 **Apps** launcher button (`Super + Alt + Space`).
- **Live Hover Previews (`WindowPickerCard.qml`)** - Hover any running taskbar icon for live Wayland window thumbnails (`ScreencopyView`) with profile avatars, workspace badges (`W1`, etc.), and per-window close buttons (0% GPU/CPU cost when closed; configurable via `hoverPreview`).
- **Smart click & drag-and-drop reorder** - Left-click focuses or toggles minimize on single-window apps (or pins a multi-window preview), middle-click opens a new window, and right-click or middle-click drag reorders pinned apps or split windows in place while left-click drag still moves the whole bar widget.
- **Scales cleanly with tall bars** - Pair with a `40 px` bar height (`--bar-height 40` or in the Settings UI) to grow app icons without blowing up system tray icons, and switch Omarchy's clock to a two-line Windows 11 layout (`HH:mm` / `dd-MM-yyyy`).

![Omarchy-windåse taskbar positioned at the top](docs/screenshots/top-bar.png)

*40 px single-bar taskbar positioned at the top with split Chrome windows and the 3×3 Apps launcher button.*

### Visual All-Apps Grid (`AppGrid.qml`)
- Triggered from the bar's 3×3 Apps button or `Super + Alt + Space`.
- Instant **type-to-filter** search across app names and desktop keywords.
- Full keyboard navigation (`Arrow keys`, `Enter`, `Delete`, `Esc`) plus right-click actions (*Open*, *Pin/Unpin*, *Uninstall*).

### Per-Window Browser Splitting & Live Browser Profiles
- **1-click *Split windows in taskbar* (`AppMenuCard.qml`)** - Right-click any taskbar icon to uncombine its windows into separate taskbar buttons with window-title tooltips (`uncombine`), persisted directly in `shell.json`.
- **Live browser profiles** - Right-click **Chrome**, **Chromium**, **Brave**, **Vivaldi**, **Edge**, **Firefox**, or **Zen** to launch any profile directly from its `Local State` / `profiles.ini` metadata.
- **Automatic multi-profile avatar badges** - Multi-profile Chrome, Chromium, Brave, Vivaldi, Edge, Firefox, and Zen windows automatically show profile badges directly on taskbar icons, tooltips, and the window preview (`windaase-config.py browser-window-profiles`).
- **100% local & privacy-respecting** - Profile detection reads only local browser metadata (`Local State` / `Sessions` for Chromium-family browsers, `profiles.ini` + `/proc/<pid>` for Firefox and Zen), automatically skips Incognito / InPrivate / Private Browsing and single-profile setups, and never stores or transmits any data.

### Windows 11 Snap Layouts, Snap Assist, Snap Resize & Aero Snap
Drag any floating window to the top edge of any monitor - or press **`Super + Z`** - to trigger the native themed **Snap Layouts** overlay (`Service.qml` + `snap_layouts.lua`) with live drop-zone previews and pixel-accurate `hyprbars` inset compensation:

```text
┌────┬────┐  ┌──────┬──┐  ┌────┬────┐  ┌──┬──┬──┐  ┌────┬────┐  ┌─────────┐
│    │    │  │      │  │  │    │    │  │  │  │  │  │    │    │  │         │
│    │    │  │      │  │  │    ├────┤  │  │  │  │  ├────┼────┤  │         │
│    │    │  │      │  │  │    │    │  │  │  │  │  │    │    │  │         │
└────┴────┘  └──────┴──┘  └────┴────┘  └──┴──┴──┘  └────┴────┘  └─────────┘
  50 / 50      65 / 35     50 | 25/25    33/33/33      2 × 2        100%
```

- **Full keyboard navigation (`Super + Z`):** Move across cards and zones with `Arrow` keys or `Tab`, jump straight to cards `1`–`7` with number keys, and press `Enter` to snap (`Esc` to cancel).
- **Windows 11 Snap Assist (`SnapAssistCard.qml`):** When you snap a floating window to one side (via `Super + Left/Right`, edge drag, or Snap Layouts) while other windows are open on the same workspace, **Snap Assist** appears in the remaining half/column so one click fills the other side cleanly.
- **Snap Resize (Coupled Divider Resizing):** Drag the shared border or gap between snapped windows with the mouse - or press **`Super + Alt + Arrow`** - to resize all adjacent panes simultaneously with zero overlap, zero gaps drift, and a live `% · %` divider indicator (`snap_resize.lua` + `seam.lua`).
- **Windows Alt+Tab (`AltTabSwitcher.qml` + `alt_tab.lua`):** Live Wayland thumbnail switcher sorted by true MRU order, including minimized windows restored cleanly in place on selection.
- **Optional Ultrawide `25 / 50 / 25` layout:** Enable *Ultrawide 25/50/25 layout* in Settings (or `ultrawide_layout = true`) to add a 7th centered wide-screen card.
- **Multi-monitor aware** - Automatically mirrors onto whichever monitor your cursor enters, respecting each monitor's reserved bar margins and gaps.
- **Aero Snap** - Drag floating windows to screen corners/edges or step cleanly between halves, quarters, maximize, and minimize via `Super + Arrow` keys (`snap.lua`).

### Multi-Monitor Display Setup (`DisplaySettingsModal.qml` + `configlib/monitors.py`)
- Press **`Super + P`** (or open **Settings → Display setup...**) for a visual Windows 11-style 2D monitor editor with magnetic edge snapping, scale presets, rotation, refresh rates, hardware **Identify** overlays (`MonitorIdentifyOverlay.qml`), and a **15-second keep-changes / auto-revert** safety dialog.
- Automatically saves per-dock hardware profiles to `~/.config/omarchy/windaase-monitors.json` and syncs `~/.config/hypr/monitors.lua` + off-screen window rescue on hotplug (`monitors.lua`).

### Native Graphical Settings UI & Opt-In Nautilus Menu
Right-click the **3×3 Apps button**, right-click any taskbar icon → *Windåse settings*, or run `omarchy-shell riisager.windaase settings` to open the centered 4-tab Windows 11-style modal (`SettingsCard.qml` + `SettingsPages.qml`):

- **Taskbar:** Bar height presets (`26` / `34` / `40` / `46 px`) + `26–56 px` slider, icon size (`Auto` or manual px), position (`Bottom` / `Top`), **Show windows** filter (`All` / `Workspace` / `Display`), two-line clock toggle, Apps button toggle.
- **Windows & Snap:** Live companion status detection (with one-click copy of `~/.config/omarchy/plugins/riisager.windaase/install.sh` when running shell-only from Marketplace) plus grouped toggles for **Window mode** (*Floating windows only* / `Super + L` lock), **Snap & Layouts** (*Snap Layouts*, *Snap Assist*, *Snap Resize*, *Aero Snap*, *Ultrawide 25/50/25*), and **Focus & Shortcuts** (*Windows Alt+Tab*, *Hover-scroll*, *Soft-maximize*, *Auto-raise*, *Windows shortcuts*).
- **Appearance:** Active window border color picker (**Theme**, **Off**, preset swatches, solid or multi-color gradient with custom hex `#RRGGBB`) and **Night light** (`1800K–6500K` color temperature + evening gamma via `hyprsunset`).
- **Power & System:** Launch **Display setup...** (persists to both `monitors.lua` and Omarchy's native `omarchy-hyprland-monitor-persist`), configure **Dim screen when idle** (`0–30 min`, `idle_dim_minutes`) using Wayland's `IdleMonitor` (`respectInhibitors`, Stay Awake aware) to dim laptop backlights before screensaver, switch the system **File chooser** between **Folio** and **GTK** (`xdg-desktop-portal`), and toggle opt-in **Files (Nautilus)** Windows right-click actions (`nautilus/windaase_context_menu.py`, auto-shown when Nautilus is installed).

![Omarchy-windåse graphical settings popup](docs/screenshots/settings.png)

*Native Settings popup (`SettingsCard.qml`) live-localized via Omarchy's language selector.*

### Hyprland Floating Ergonomics
- **Soft-maximize (no `hasfullscreen` click-trap)** - Replaces Hyprland's native `fullscreen = 1` on floating workspaces with an edge-to-edge floating geometry restore/maximize (leaving true `fullscreen = 2` untouched), so clicking overlapping windows on top never locks input behind a maximized layer.
- **Auto-raise on focus** - Automatically brings the focused floating window to the top of the z-order.
- **Hover-scroll (`follow_mouse = 2`)** - Enforces scroll-under-cursor on floating workspaces without stealing keyboard focus until you click (`focus.lua`).
- **In-process Show Desktop (`Super + D`)** - Pure Lua workspace minimize/restore toggle (`show_desktop.lua`) with zero subprocess spawning.

### All 50 Omarchy Locales with RTL
- Ships translation catalogs for **all 50 locales** in `/usr/share/omarchy/default/i18n/locales.json` (`i18n/*.json`), reusing Omarchy's official translations for shared strings and switching live with *Omarchy Setup → Language*.
- Automatically mirrors card and popup layouts for RTL languages (**Arabic** `ar`, **Persian** `fa`, **Hebrew** `he`, **Urdu** `ur`).

---

## Quick Start

### Option A - Full Windows 11 Desktop Experience (Recommended)

Installs the Omarchy shell plugin + `hypr.windaase` Lua module, moves the bar to the bottom, disables `omarchy.dock`, and sets workspaces to `floating` by default:

```bash
git clone https://github.com/riisager/omarchy-windaase.git
cd omarchy-windaase
./install.sh --full --bar-height 40
```

> Want standard bar height (`26 px`) instead? Drop `--bar-height 40`.  
> Prefer to keep your existing bar position and tiling defaults? Run `./install.sh` without `--full` (still disables `omarchy.dock` by default so you don't get two docks; pass `--keep-dock` if you want both).

### Option B - Shell Plugin Only (Omarchy Marketplace or CLI)

Install directly from **Omarchy Setup → Plugins**, or via CLI:

```bash
omarchy plugin add https://github.com/riisager/omarchy-windaase.git --enable
```

Or from a local clone:

```bash
./install.sh --shell-only
```

*(Shell-only installs the taskbar widget, All-Apps grid, settings popup, and Snap Layouts/Assist/Resize overlay host; `hypr.windaase` handles drag-snap, Snap Assist, Snap Resize, Aero Snap, soft-maximize, auto-raise, hover-scroll, and `Super + D`/`Super + Z`. If you installed via `omarchy plugin add` or the Omarchy Marketplace, you can run `~/.config/omarchy/plugins/riisager.windaase/install.sh` anytime to add the Hyprland companion while preserving `omarchy plugin update`.)*

### Installer Flags

| Flag | Effect |
| --- | --- |
| `(default)` | Installs `riisager.windaase` shell plugin + `hypr.windaase` Lua module, loads it in `~/.config/hypr/hyprland.lua`, and disables built-in `omarchy.dock`. |
| `--full` | Default install + sets workspace layout to `floating` and moves bar to `bottom`. |
| `--shell-only` | Installs only the Quickshell plugin (skips Hyprland Lua files and bindings) and disables `omarchy.dock`. |
| `--keep-dock` | Keep the built-in `omarchy.dock` enabled alongside Omarchy-windåse. |
| `--bar-height <px>` | Sets `[bar] size-horizontal` (`24–64 px`) atomically in `~/.config/omarchy/shell.toml`. |

`install.sh` stages and runs `omarchy plugin validate` before swapping directories, and automatically creates timestamped `.bak-*` backups before modifying `hyprland.lua`, `shell.json`, or `shell.toml`. Passing `--full` also backs up `~/.local/state/omarchy/workspace-layouts` and preserves any pre-existing per-workspace layout overrides for empty workspaces.

---

## Shortcuts

### Keyboard Shortcuts

| Shortcut | Floating Workspace / Window | Tiled Fallback / Action |
| --- | --- | --- |
| `Super + Alt + Space` | Toggle visual **All-Apps Grid** | Same |
| `Super + Z` | Toggle click **Snap Layouts** bar | Same |
| `Super + Left` / `Right` | Snap left/right half (or step from top/bottom/opposite snap) | Focus left / right |
| `Super + Up` | Soft-maximize (or promote left/right half → top corner) | Focus up |
| `Super + Down` | Un-maximize / un-snap step by step / minimize window | Focus down |
| `Super + Alt + Left` / `Right` / `Up` / `Down` | Step shared divider ratio (`25 / 35 / 50 / 65 / 75%`) across snapped windows | Move window into group |
| `Super + P` | Open visual **Display Setup** editor | Same |
| `Alt + Tab` / `Alt + Shift + Tab` | Live MRU **Windows Alt+Tab** thumbnail switcher | Same |
| `Super + D` | Toggle **Show Desktop** (minimize / restore workspace) | Same |
| `Super + E` | Open File Manager (`nautilus`) | Same |
| `Super + .` | Open native **Emoji Picker** (`omarchy.emojis`) | Same |
| `Super + L` *(with Only floating windows)* | Lock screen (`omarchy-system-lock`) | Unbound tiling shortcuts |
| `Alt + F4` | Close active window | Same |

### Taskbar Mouse Actions

| Input | Target | Action |
| --- | --- | --- |
| **Hover** | Running taskbar app icon | Open upward live thumbnail preview (`ScreencopyView`) with title, workspace badge & close button (`hoverPreview: true`) |
| **Left-click** | Single-window / pinned app | Focus, minimize if already focused, or launch |
| **Right-click / Middle-click drag** | Any taskbar app icon | Reorder pinned apps, split windows, or running icons in place (left-click drag moves the bar widget) |
| **Left-click** | Multi-window grouped app | Pin open upward window preview / picker (`WindowPickerCard.qml`) |
| **Middle-click** | Any taskbar app icon | Open a new window (`gtk-launch` / entry command) |
| **Right-click** | Any taskbar app icon | Open context menu (Chrome/Chromium/Brave/Vivaldi/Edge/Firefox/Zen profiles, Pin/Unpin, *Split windows in taskbar*, *Windåse settings*, Close all) |
| **Right-click** | 3×3 **Apps** button | Open **Omarchy-windåse** Settings popup |

### Shell IPC

```bash
omarchy-shell riisager.windaase apps      # Toggle visual All-Apps Grid
omarchy-shell riisager.windaase settings  # Toggle Windåse Settings popup
omarchy-shell riisager.windaase displays  # Toggle Display Setup modal
omarchy-shell riisager.windaase identify  # Flash display number badges on all monitors
```

---

## Configuration

### Graphical Settings (No Terminal Needed)
Most users never need to touch a config file:
- Right-click the **3×3 Apps button** (or any taskbar icon → *Windåse settings*) to tweak bar height, icon size, position, clock style, and live Hyprland toggles.
- Right-click any taskbar icon → ***Split windows in taskbar*** to toggle per-window splitting (`uncombine`) in one click.

### Taskbar Options in `~/.config/omarchy/shell.json`

Configure placement in `bar.layout`, override icon size (`0` = automatic scaling with bar height), filter shown windows via `windowFilter` (`"all"`, `"workspace"`, or `"monitor"`), toggle hover thumbnails (`hoverPreview`), toggle the 3×3 Apps button (`showAppsButton`), or pre-configure uncombined desktop IDs:

```json
{
  "bar": {
    "position": "bottom",
    "layout": {
      "left": [
        { "id": "omarchy.menu" },
        { "id": "omarchy.workspaces" },
        {
          "id": "riisager.windaase",
          "showAppsButton": true,
          "hoverPreview": true,
          "iconSize": 0,
          "windowFilter": "all",
          "uncombine": ["google-chrome"]
        }
      ],
      "right": [
        { "id": "omarchy.clock", "format": "HH:mm\ndd-MM-yyyy" }
      ]
    }
  }
}
```

### Tall Bar & Two-Line Windows 11 Clock
Omarchy 4.5 reads user overrides from `~/.config/omarchy/shell.toml`, keeping them intact across theme changes and updates:

```toml
[bar]
size-horizontal = 40
```

Or run `./windaase-config.py bar-height 40` / `./windaase-config.py two-line-clock on` (or toggle directly in **Settings**).

### Hyprland Options (`~/.config/hypr/hyprland.lua` & `~/.config/omarchy/windaase.json`)

The graphical Settings popup writes Hyprland toggles atomically to `~/.config/omarchy/windaase.json` and reloads Hyprland. Any explicit option passed to `setup({...})` in `~/.config/hypr/hyprland.lua` takes precedence over `windaase.json` and built-in defaults:

```lua
require("hypr.windaase").setup({
  aero_snap = true,         -- Super + Arrow keys & edge-drag snap
  snap_layouts = true,      -- Top-edge drag Snap Layouts & Super + Z
  snap_assist = true,       -- Show Snap Assist picker after half/side snap
  snap_resize = true,       -- Coupled mouse border & Super + Alt + Arrow divider resize
  ultrawide_layout = false, -- Add 7th 25/50/25 layout card in Snap Layouts
  floating_only = false,    -- Keep all workspaces floating, bind Super + L to lock, unbind tiling keys
  soft_maximize = true,     -- Edge-to-edge maximize without fullscreen=1 click lock
  auto_raise = true,        -- Raise floating window to top on focus
  hover_scroll = true,      -- Enforce input.follow_mouse = 2
  shortcuts = true,         -- Alt+F4, Super+D, Super+P, Super+E, Super+., Super+Alt+Space, Super+Home, Super+Alt+P
  alt_tab = true,           -- Windows-style MRU Alt+Tab switcher with live thumbnails
  active_border_color = "", -- "", "none", "#rrggbb", or "#c1 #c2 [45deg]" gradient override
  gap_out = 8,              -- Outer gap around snapped work area (px)
  gap_in = 8,               -- Inner gap between snapped zones (px)
})
```

### Customizing Snap Layouts
Edit [`layouts.json`](layouts.json) to adjust card dimensions (`cardW`, `cardH`, `cardGap`, `padX`, `padY`, `topMargin`) or zone fractions (`rx`, `ry`, `rw`, `rh`, `max`). Both `Service.qml`/`SnapOverlayWindow.qml` (`js/SnapLayoutMath.js`) and `hypr/windaase/layouts_config.lua` load the same file.

---

## Architecture

```text
omarchy-windaase/
├── manifest.json               # Omarchy shell plugin manifest (service + bar-widget)
├── BarWidget.qml               # In-bar taskbar state & popup orchestrator
├── TaskbarPopouts.qml          # Hover preview, context menu & settings modal host
├── AppsLauncherSlot.qml        # 3×3 Apps launcher slot button
├── TaskbarSlot.qml             # Individual taskbar icon, drag physics, badges & tooltip
├── WindowPickerCard.qml        # Live window thumbnail preview & grouped-window picker
├── AppMenuCard.qml             # Context menu (browser profiles, actions & split toggle)
├── BrowserProfileTracker.qml   # Background browser profile resolver (Linux & Wayland PIDs)
├── ProfileAvatar.qml           # Shared circular browser profile avatar with initial fallback
├── SettingsCard.qml            # Centered Windows 11-style settings modal & sidebar rail
├── SettingsPages.qml           # Grouped settings pages (Taskbar, Windows, Appearance, Power)
├── BorderColorPicker.qml       # Visual HSV spectrum & multi-color gradient border editor
├── IdleDimController.qml       # Wayland IdleMonitor & Stay Awake listener for laptop dimming
├── DisplaySettingsModal.qml    # Visual multi-monitor settings controller & 15s revert safety
├── MonitorCanvas.qml           # Interactive 2D monitor canvas with magnetic edge snapping
├── MonitorInspector.qml        # Selected monitor properties (enable, scale, rotation, mode)
├── MonitorIdentifyOverlay.qml  # Hardware monitor badge overlay (Identify)
├── SnapOverlayWindow.qml       # Per-screen Snap Layouts, preview box, Snap Assist & resize divider
├── SnapAssistCard.qml          # Windows 11-style Snap Assist window picker card
├── AltTabOverlayWindow.qml     # Per-screen Alt+Tab backdrop & session host
├── AltTabSwitcher.qml          # Live-thumbnail Alt+Tab card carousel
├── Service.qml                 # Overlay coordinator & ShellIpc (riisager.windaase)
├── AppGrid.qml                 # Self-contained visual All-Apps launcher overlay
├── TaskbarModel.js             # Taskbar grouping, ordering, settings defaults & icon helpers
├── js/
│   ├── AppSearch.js            # AppGrid search filtering, sorting & launch argv builder
│   ├── BrowserProfiles.js      # Browser Local State / profiles.ini parsers & badge formatters
│   ├── ColorMath.js            # HSV spectrum math, solid/gradient border normalization & presets
│   ├── MonitorLayout.js        # 2D canvas projection, magnetic snapping & scale presets
│   ├── SnapLayoutMath.js       # Snap zone math, Snap Assist filtering & Snap Group detection
│   └── WindowActions.js        # Toplevel normalization & hyprctl dispatch chain builders
├── windaase-config.py          # Thin CLI entry point delegating to configlib/*
├── configlib/
│   ├── common.py               # File locks, atomic writes, Hypr option registry & shell helpers
│   ├── shell_cfg.py            # shell.toml / shell.json / border color / workspace layout writers
│   ├── idle_dim.py             # Laptop backlight detection, dim/restore state & idle-dim CLI
│   ├── monitors.py             # Monitor matchKeys, dock profiles, clamshell & monitors.lua sync
│   ├── browsers.py             # Multi-browser profile & window PID inspection
│   ├── lua_strip.py            # Safe AST/token stripper for hyprland.lua on uninstall
│   └── nautilus_cfg.py         # Opt-in Nautilus context menu installer/uninstaller
├── nautilus/
│   └── windaase_context_menu.py # Nautilus context menu extension (Terminal / Code)
├── layouts.json                # Single source of truth for Snap Layouts geometry
├── i18n/*.json                 # All 50 Omarchy locale catalogs (+ automatic RTL support)
├── hypr/
│   ├── windaase.lua            # Public entry point: require("hypr.windaase").setup(opts)
│   └── windaase/
│       ├── runtime.lua         # Reload generation guard, dry-run detection & Super+K command helper
│       ├── layouts_config.lua  # Minimal JSON decoder, layouts.json loader & zone hit-testing
│       ├── seam.lua            # Coupled Snap Resize seam-graph solver & edge detection
│       ├── geometry.lua        # Monitor work-area math, frame insets & multi-monitor rescue
│       ├── rescue.lua          # Monitor moves, dock-disconnect rescue & popup-jump containment
│       ├── snap.lua            # Aero Snap, soft-maximize & auto-raise
│       ├── snap_layouts.lua    # Event-driven drag monitor (0% idle CPU) & Super+Z overlay
│       ├── snap_resize.lua     # Coupled Snap Group divider resizing (mouse + Super+Alt+Arrows)
│       ├── alt_tab.lua         # Windows-style MRU Alt+Tab backend & session binds
│       ├── floating_only.lua   # Opt-in floating workspace lockdown & Win+L lock screen
│       ├── monitors.lua        # Hotplug dock-profile synchronization trigger
│       ├── focus.lua           # follow_mouse = 2 enforcement
│       └── show_desktop.lua    # In-process Super+D workspace minimize/restore toggle
├── tests/
│   ├── run.sh                  # Full verification runner (syntax, Lua, JS, Python, hygiene, shellcheck)
│   ├── taskbar_model.test.js   # JS modules & full 50-locale key/placeholder parity tests
│   ├── geometry_test.lua       # Snap zone math, seam solver, monitor rescue & JSON tests
│   ├── modules_test.lua        # Stateful Lua module tests under hl/o mock (reload & Super+K)
│   ├── config_helper_test.py   # Atomic config, uninstall, Nautilus & multi-monitor profile tests
│   └── hygiene_test.py         # QML/JS/Lua/Python contract parity, packaging & modularity tests
├── docs/screenshots/           # README screenshots
├── install.sh                  # Validated staging-swap installer (--shell-only / --full / --keep-dock / --bar-height)
├── uninstall.sh                # Clean removal + optional --restore-stock
└── LICENSE                     # MIT
```

<details>
<summary><strong>How runtime coordination works (0% idle CPU)</strong></summary>

1. **Hyprland → Quickshell IPC via `$XDG_RUNTIME_DIR`:** `snap_layouts.lua` and `snap_resize.lua` wake only on Hyprland window/drag events and write `$XDG_RUNTIME_DIR/omarchy-windaase-snap.json` atomically (`rename`). `Service.qml` watches that file with `FileView` and renders the Snap Layouts card overlay, live drop-zone highlight, or click-through Snap Resize divider pill only while active.
2. **Single-source geometry:** Both `Service.qml` (hit-test UI preview) and `hypr/windaase/geometry.lua` (cursor hit-test & final `hyprctl` target calculation) read `layouts.json`, accounting for `hyprbars` titlebars and border widths.
3. **Atomic settings writes:** `SettingsCard.qml` invokes `windaase-config.py` with argv execution (`Util.execArgv`), updating `shell.toml`, `shell.json`, and `windaase.json` via temporary files + `os.replace` so theme changes or concurrent readers never observe partial files.
4. **Zero-downtime reloads:** `install.sh` validates the staged bundle with `omarchy plugin validate` before atomically swapping `~/.config/omarchy/plugins/riisager.windaase`, preventing transient missing-file QML errors during live updates.
5. **On-demand live thumbnails & local-only profile detection:** `ScreencopyView` is instantiated inside a `Loader` only while a preview card is open (and skipped for minimized windows), keeping idle GPU/CPU usage at 0%. Browser profile detection runs read-only locally with zero network access.

</details>

---

## Development & Testing

```bash
./tests/run.sh
```

`tests/run.sh` runs syntax checks (`py_compile`, `node --check`, `luac -p`, `bash -n`, `shellcheck`), Lua geometry & stateful module suites, JS model tests (including key parity, non-empty translations, and `%1`/`%2` placeholder checks across all 50 `i18n/*.json` catalogs), Python config/monitor/installer tests, cross-language hygiene checks, and `omarchy plugin validate`.

---

## Uninstall

```bash
./uninstall.sh                  # Remove plugin, Hyprland Lua module & windaase.json
./uninstall.sh --restore-stock  # Also restore omarchy.dock, reset bar height, and move bar to top
```

`uninstall.sh` automatically backs up `~/.config/hypr/hyprland.lua` and cleanly removes both single-line and multiline `require("hypr.windaase").setup({...})` blocks (validating the result with `luac -p` when available). If `hyprland.lua` contains a custom `hypr.windaase` expression that cannot be removed safely, `uninstall.sh` leaves both `hyprland.lua` and `~/.config/hypr/windaase*` untouched and exits non-zero so Hyprland stays valid.

---

## Requirements & License

- **Requirements:** Omarchy 4.5 (Hyprland with Lua config runtime + Quickshell shell plugins).
- **License:** [MIT](LICENSE) © 2026 Søren Riisager
