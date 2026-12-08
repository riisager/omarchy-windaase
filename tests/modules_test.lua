-- Behavioral unit tests for stateful hypr.windaase Lua modules under a standalone hl/o mock.

local script_dir = debug.getinfo(1, "S").source:match("@(.*/)") or "./"
local repo_root = script_dir .. "../"
package.path = repo_root .. "?.lua;" .. package.path

local function make_harness()
  local state = {
    config = {
      ["general.border_size"] = 2,
      ["plugin.hyprbars.bar_height"] = 30,
      ["input.follow_mouse"] = 0,
    },
    get_config_calls = {},
    dispatches = {},
    exec_cmds = {},
    hooks = {},
    timers = {},
    binds = {},
    unbinds = {},
    rebinds = {},
    workspace_modes = {},
    windows = {},
    workspaces = { { id = 1, name = "1" } },
    monitors = { { id = 0, name = "DP-1", x = 0, y = 0, width = 1920, height = 1200, scale = 1, transform = 0 } },
    active_window = nil,
    active_workspace = { id = 1, name = "1" },
    active_monitor = nil,
  }
  state.active_monitor = state.monitors[1]

  local function record_dsp(kind, tbl)
    local copy = { _kind = kind }
    for k, v in pairs(tbl or {}) do
      copy[k] = v
    end
    return copy
  end

  local hl_mock = {
    dsp = {
      window = {
        tag = function(t) return record_dsp("window.tag", t) end,
        set_prop = function(t) return record_dsp("window.set_prop", t) end,
        move = function(t) return record_dsp("window.move", t) end,
        alter_zorder = function(t) return record_dsp("window.alter_zorder", t) end,
        float = function(t) return record_dsp("window.float", t) end,
        pin = function(t) return record_dsp("window.pin", t) end,
        resize = function(t) return record_dsp("window.resize", t) end,
        center = function(t) return record_dsp("window.center", t) end,
        fullscreen = function(t) return record_dsp("window.fullscreen", t) end,
        close = function(t) return record_dsp("window.close", t) end,
      },
      workspace = {
        toggle_special = function(name) return record_dsp("workspace.toggle_special", { name = name }) end,
      },
      focus = function(t) return record_dsp("focus", t) end,
    },
    get_config = function(key)
      state.get_config_calls[key] = (state.get_config_calls[key] or 0) + 1
      return state.config[key]
    end,
    config = function(tbl)
      if type(tbl) == "table" and type(tbl.input) == "table" and tbl.input.follow_mouse ~= nil then
        state.config["input.follow_mouse"] = tbl.input.follow_mouse
      end
      if type(tbl) == "table" and type(tbl.general) == "table" and type(tbl.general.col) == "table"
        and tbl.general.col.active_border ~= nil then
        state.config["general.col.active_border"] = tbl.general.col.active_border
      end
      if type(tbl) == "table" and type(tbl.group) == "table" and type(tbl.group.col) == "table"
        and tbl.group.col.border_active ~= nil then
        state.config["group.col.border_active"] = tbl.group.col.border_active
      end
    end,
    dispatch = function(cmd)
      state.dispatches[#state.dispatches + 1] = cmd
      if type(cmd) == "table" and type(cmd.window) == "table" then
        if cmd._kind == "window.resize" and cmd.relative == false then
          cmd.window.size = { x = cmd.x, y = cmd.y }
        elseif cmd._kind == "window.move" and cmd.relative == false then
          cmd.window.at = { x = cmd.x, y = cmd.y }
        elseif cmd._kind == "window.move" and cmd.workspace ~= nil then
          local ws_str = tostring(cmd.workspace)
          cmd.window.workspace = { id = tonumber(ws_str) or -98, name = ws_str }
        elseif cmd._kind == "window.tag" and type(cmd.tag) == "string" and cmd.tag:sub(1, 1) == "-" then
          local drop = cmd.tag:sub(2)
          local kept = {}
          for _, tg in ipairs(cmd.window.tags or {}) do
            if tg ~= drop then
              kept[#kept + 1] = tg
            end
          end
          cmd.window.tags = kept
        end
      elseif type(cmd) == "table" and cmd._kind == "workspace.toggle_special" and cmd.name == "minimized" then
        for _, ws in ipairs(state.workspaces) do
          if ws.name == "special:minimized" then
            ws.visible = not ws.visible
          end
        end
      end
    end,
    exec_cmd = function(cmd)
      state.exec_cmds[#state.exec_cmds + 1] = cmd
    end,
    on = function(ev, fn)
      state.hooks[ev] = state.hooks[ev] or {}
      state.hooks[ev][#state.hooks[ev] + 1] = fn
    end,
    timer = function(fn, opts)
      state.timers[#state.timers + 1] = { fn = fn, opts = opts }
    end,
    bind = function(keys, fn, opts)
      local kb = { keys = keys, fn = fn, opts = opts, enabled = true }
      function kb:set_enabled(val) self.enabled = val == true end
      state.binds[#state.binds + 1] = kb
      return kb
    end,
    unbind = function(keys)
      state.unbinds[#state.unbinds + 1] = keys
    end,
    get_windows = function()
      return state.windows
    end,
    get_workspace_windows = function(ws_str)
      local out = {}
      for _, w in ipairs(state.windows) do
        local wname = w.workspace and w.workspace.name or (w.workspace and tostring(w.workspace.id) or "")
        local wid = w.workspace and w.workspace.id and tostring(w.workspace.id) or ""
        if wname == tostring(ws_str) or wid == tostring(ws_str) then
          out[#out + 1] = w
        end
      end
      return out
    end,
    get_window = function(spec)
      local addr = tostring(spec or ""):match("^address:(.+)$")
      for _, w in ipairs(state.windows) do
        if w.address == addr then
          return w
        end
      end
      return nil
    end,
    get_workspaces = function()
      return state.workspaces
    end,
    get_workspace = function(name)
      local key = tostring(name or "")
      for _, ws in ipairs(state.workspaces) do
        if ws.name == key or tostring(ws.id) == key then
          return ws
        end
      end
      return nil
    end,
    get_active_window = function()
      return state.active_window
    end,
    get_active_workspace = function()
      return state.active_workspace
    end,
    get_monitors = function()
      return state.monitors
    end,
    get_monitor = function(name)
      for _, m in ipairs(state.monitors) do
        if m.name == name then
          return m
        end
      end
      return nil
    end,
    get_active_monitor = function()
      return state.active_monitor
    end,
    get_cursor_pos = function()
      return { x = 500, y = 500 }
    end,
  }

  local orig_workspace_mode_calls = 0
  local function base_workspace_mode(spec)
    orig_workspace_mode_calls = orig_workspace_mode_calls + 1
    state.workspace_modes[#state.workspace_modes + 1] = spec
  end

  local o_mock = {
    workspace_mode = base_workspace_mode,
    bind_commands = {},
    rebind = function(keys, desc, action, opts)
      state.rebinds[#state.rebinds + 1] = { keys = keys, desc = desc, action = action, opts = opts }
    end,
  }

  local function flush_timers()
    local batch = state.timers
    state.timers = {}
    for _, t in ipairs(batch) do
      t.fn()
    end
  end

  local function emit(ev, arg)
    for _, fn in ipairs(state.hooks[ev] or {}) do
      fn(arg)
    end
  end

  local function orig_mode_call_count()
    return orig_workspace_mode_calls
  end

  _G.hl = hl_mock
  _G.o = o_mock
  return state, flush_timers, emit, base_workspace_mode, orig_mode_call_count
end

-- 1. geometry.get_window_frame_insets caches config lookups until invalidated
do
  local state = make_harness()
  local geometry = require("hypr.windaase.geometry")
  geometry.invalidate_frame_insets_cache()

  local w_float = { floating = true, tags = { "omarchy-floating-workspace" } }
  local b1, tb1 = geometry.get_window_frame_insets(w_float)
  local b2, tb2 = geometry.get_window_frame_insets(w_float)
  assert(b1 == 2 and tb1 == 30 and b2 == 2 and tb2 == 30, "frame insets values mismatch")
  assert(state.get_config_calls["general.border_size"] == 1, "border_size should be cached across calls")
  assert(state.get_config_calls["plugin.hyprbars.bar_height"] == 1, "bar_height should be cached across calls")

  state.config["general.border_size"] = 4
  geometry.invalidate_frame_insets_cache()
  local b3 = geometry.get_window_frame_insets(w_float)
  assert(b3 == 4 and state.get_config_calls["general.border_size"] == 2, "invalidate_frame_insets_cache must refresh config")
end

-- 2. floating_only intercepts workspace_mode, locks Super+L, unbinds tiling keys, and restores cleanly
do
  local state, flush_timers, _, base_fn = make_harness()
  state.workspaces = { { id = 1, name = "1" }, { id = 2, name = "2" } }
  local floating_only = require("hypr.windaase.floating_only")

  floating_only.setup({ floating_only = true, shortcuts = true })
  assert(_G.o.workspace_mode ~= base_fn, "floating_only must wrap o.workspace_mode")

  local lock_rebound = false
  for _, rb in ipairs(state.rebinds) do
    if rb.keys == "SUPER + L" and rb.action == "omarchy-system-lock" then
      lock_rebound = true
    end
  end
  assert(lock_rebound, "floating_only must rebind SUPER + L to omarchy-system-lock")
  local unbound_xf86_display = false
  for _, u in ipairs(state.unbinds) do
    if u == "XF86Display" then
      unbound_xf86_display = true
    end
  end
  assert(unbound_xf86_display, "floating_only must unbind XF86Display")
  assert(#state.unbinds >= 6, "floating_only must unbind tiling/layout-switch keys")

  local prev_count = #state.workspace_modes
  _G.o.workspace_mode({ workspace = "2", mode = "dwindle" })
  assert(state.workspace_modes[prev_count + 1].mode == "floating", "non-floating workspace_mode call must coerce to floating")
  flush_timers()

  local tmp_h = assert(io.popen("mktemp -d"))
  local tmp_state = assert(tmp_h:read("*l"))
  tmp_h:close()
  local layouts_dir = tmp_state .. "/omarchy/workspace-layouts"
  os.execute(string.format('mkdir -p "%s"', layouts_dir))

  local ws_list = { { id = 1, name = "1" } }
  assert(floating_only.workspace_layouts_need_sync(tmp_state, ws_list) == true, "missing default.lua must request sync")

  local df = assert(io.open(layouts_dir .. "/default.lua", "w"))
  df:write('o.workspace_mode({ default = "floating" })\n')
  df:close()
  assert(floating_only.workspace_layouts_need_sync(tmp_state, ws_list) == false, "floating default with no stale workspace files should not sync")

  local w1f = assert(io.open(layouts_dir .. "/1.lua", "w"))
  w1f:write('o.workspace_mode({ workspace = "1", mode = "dwindle" })\n')
  w1f:close()
  assert(floating_only.workspace_layouts_need_sync(tmp_state, ws_list) == true, "non-floating 1.lua must request sync")

  local w1f_float = assert(io.open(layouts_dir .. "/1.lua", "w"))
  w1f_float:write('o.workspace_mode({ workspace = "1", mode = "floating" })\n')
  w1f_float:close()
  assert(floating_only.workspace_layouts_need_sync(tmp_state, ws_list) == false, "floating 1.lua should not request sync")

  os.execute(string.format('rm -rf "%s"', tmp_state))

  -- Tiled regular window via titlebar tile button is re-floated; fullscreen & special ws are skipped
  local tiled_win = {
    address = "0xtile01",
    floating = false,
    mapped = true,
    fullscreen = 0,
    workspace = { id = 1, name = "1" },
  }
  local fs_win = {
    address = "0xfs01",
    floating = false,
    mapped = true,
    fullscreen = 2,
    workspace = { id = 1, name = "1" },
  }
  local special_win = {
    address = "0xspec01",
    floating = false,
    mapped = true,
    fullscreen = 0,
    workspace = { id = -98, name = "special:minimized" },
  }
  state.windows = { tiled_win, fs_win, special_win }
  local prev_dispatches = #state.dispatches
  for _, cb in ipairs(state.hooks["window.update_state"] or {}) do
    cb(tiled_win)
    cb(fs_win)
    cb(special_win)
  end
  flush_timers()
  local float_on_calls = 0
  for i = prev_dispatches + 1, #state.dispatches do
    local d = state.dispatches[i]
    if d._kind == "window.float" and d.action == "on" then
      assert(d.window and d.window.address == "0xtile01", "only regular tiled window should be re-floated")
      float_on_calls = float_on_calls + 1
    end
  end
  assert(float_on_calls == 1, "window.update_state must re-float tiled regular window")

  -- Previously floating window retains its exact pre-tile size & position on re-float
  local geom_win = {
    address = "0xgeom01",
    floating = true,
    mapped = true,
    fullscreen = 0,
    workspace = { id = 1, name = "1" },
    monitor = state.monitors[1],
    at = { x = 320, y = 140 },
    size = { x = 1100, y = 760 },
  }
  state.windows[#state.windows + 1] = geom_win
  for _, cb in ipairs(state.hooks["window.active"] or {}) do
    cb(geom_win)
  end
  geom_win.floating = false
  geom_win.at = { x = 2, y = 32 }
  geom_win.size = { x = 1916, y = 1126 }
  for _, cb in ipairs(state.hooks["window.update_state"] or {}) do
    cb(geom_win)
  end
  flush_timers()
  assert(
    geom_win.at.x == 320 and geom_win.at.y == 140 and geom_win.size.x == 1100 and geom_win.size.y == 760,
    string.format(
      "re-float must restore saved floating geometry (320,140) 1100x760, got (%d,%d) %dx%d",
      geom_win.at.x, geom_win.at.y, geom_win.size.x, geom_win.size.y
    )
  )

  -- snap.get_normal_geom takes precedence over older last_floating_geom snapshots
  local snap = require("hypr.windaase.snap")
  snap.setup({ aero_snap = false, soft_maximize = true, auto_raise = false })
  geom_win.floating = true
  geom_win.at = { x = 440, y = 180 }
  geom_win.size = { x = 980, y = 680 }
  snap.record_normal_geom(geom_win)
  geom_win.floating = false
  geom_win.at = { x = 2, y = 32 }
  geom_win.size = { x = 1916, y = 1126 }
  for _, cb in ipairs(state.hooks["window.update_state"] or {}) do
    cb(geom_win)
  end
  flush_timers()
  assert(
    geom_win.at.x == 440 and geom_win.at.y == 180 and geom_win.size.x == 980 and geom_win.size.y == 680,
    string.format(
      "snap.get_normal_geom must override stale focus snapshot, got (%d,%d) %dx%d",
      geom_win.at.x, geom_win.at.y, geom_win.size.x, geom_win.size.y
    )
  )

  for _, cb in ipairs(state.hooks["window.destroy"] or {}) do
    cb(geom_win)
  end

  floating_only.setup({ floating_only = false })
  assert(_G.o.workspace_mode == base_fn, "disabling floating_only must restore original o.workspace_mode")
  local after_disable = #state.dispatches
  for _, cb in ipairs(state.hooks["window.update_state"] or {}) do
    cb(tiled_win)
  end
  flush_timers()
  assert(#state.dispatches == after_disable, "window.update_state must not re-float when floating_only = false")
end

-- 3. show_desktop tags and minimizes open windows, then restores and strips transient tags
do
  local state = make_harness()
  local w1 = {
    address = "0x1111",
    floating = true,
    mapped = true,
    pinned = false,
    tags = {},
    workspace = { id = 1, name = "1" },
  }
  local w2 = {
    address = "0x2222",
    floating = true,
    mapped = true,
    pinned = true,
    tags = {},
    workspace = { id = 1, name = "1" },
  }
  state.windows = { w1, w2 }
  local show_desktop = require("hypr.windaase.show_desktop")

  -- First toggle minimizes w1 (skipping pinned w2)
  show_desktop.toggle()
  local tagged_show, moved_min = false, false
  for _, d in ipairs(state.dispatches) do
    if d._kind == "window.tag" and d.tag == "+omarchy-showdesktop-1" and d.window == w1 then
      tagged_show = true
    end
    if d._kind == "window.move" and d.workspace == "special:minimized" and d.window == w1 then
      moved_min = true
    end
    assert(d.window ~= w2, "pinned window must never be minimized by show_desktop")
  end
  assert(tagged_show and moved_min, "show_desktop must tag and minimize open non-pinned window")

  -- Simulate w1 now living on special:minimized with transient tags, then toggle back
  w1.workspace = { id = -99, name = "special:minimized" }
  w1.tags = { "omarchy-minimized-from-1", "omarchy-showdesktop-1" }
  state.dispatches = {}
  show_desktop.toggle()

  local stripped, restored = false, false
  for _, d in ipairs(state.dispatches) do
    if d._kind == "window.tag" and d.tag == "-omarchy-showdesktop-1" then
      stripped = true
    end
    if d._kind == "window.move" and d.workspace == "1" and d.window == w1 then
      restored = true
    end
  end
  assert(stripped and restored, "second toggle must strip transient tags and restore window to workspace 1")
end

-- 4. alt_tab steps through MRU windows, prunes closed windows, and commits cleanly
do
  local state, flush_timers, emit = make_harness()
  local rt_dir = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
  local alttab_file = rt_dir .. "/omarchy-windaase-alttab.json"
  local w1 = { address = "0xaaaa", mapped = true, focus_history_id = 0, workspace = { id = 1, name = "1" }, monitor = state.monitors[1] }
  local w2 = { address = "0xbbbb", mapped = true, focus_history_id = 1, workspace = { id = 1, name = "1" }, monitor = state.monitors[1] }
  state.windows = { w1, w2 }
  state.active_window = w1

  local alt_tab = require("hypr.windaase.alt_tab")
  alt_tab.setup({ alt_tab = true })

  assert(alt_tab.step(1) == true, "alt_tab.step should start session with 2 windows")
  local f = assert(io.open(alttab_file, "r"), "expected alt_tab state json file")
  local raw = f:read("*a")
  f:close()
  assert(raw:find('"open":true') and raw:find('"selected":1'), "initial Alt+Tab forward should select 2nd MRU window (index 1)")

  -- Destroy second window while session open -> falls back to remaining window (index 0)
  emit("window.destroy", { address = "0xbbbb" })
  state.windows = { w1 }
  assert(alt_tab.commit(false) == true, "alt_tab.commit should succeed for remaining window")
  local f2 = assert(io.open(alttab_file, "r"))
  local closed_raw = f2:read("*a")
  f2:close()
  assert(closed_raw:find('"open":false'), "commit must close Alt+Tab state")
  os.remove(alttab_file)
  flush_timers()
end

-- 5. focus & monitors debounce coalescing
do
  local state, flush_timers, emit = make_harness()
  local focus = require("hypr.windaase.focus")
  focus.setup(true)
  assert(state.config["input.follow_mouse"] == 2, "focus.setup(true) must enable follow_mouse=2")
  state.config["input.follow_mouse"] = 0
  emit("workspace.active")
  flush_timers()
  assert(state.config["input.follow_mouse"] == 2, "workspace.active hook must restore follow_mouse=2")

  local monitors = require("hypr.windaase.monitors")
  state.monitors = {} -- triggers apply_profile path when any_monitor_enabled() is false without requiring profiles file on disk
  monitors.setup({})
  local baseline_timers = #state.timers
  emit("monitor.added")
  emit("monitor.removed")
  emit("monitor.added")
  assert(#state.timers >= baseline_timers + 3, "hotplug hooks should schedule debounced timers")
  -- Flush once: seq check ensures at most one apply call runs even across coalesced events
  local orig_exec_count = #state.exec_cmds
  flush_timers()
  assert(#state.exec_cmds <= orig_exec_count + 1, "debounced monitor hotplug must coalesce into at most 1 apply_profile call")
end

-- 6. runtime.bump_generation invalidates prior-generation timers after simulated hyprctl reload
do
  local state, flush_timers = make_harness()
  local w_float = {
    address = "0x9999",
    floating = true,
    fullscreen = 0,
    at = { x = 100, y = 100 },
    size = { x = 600, y = 400 },
    workspace = { id = 1, name = "1" },
    monitor = state.monitors[1],
  }
  state.windows = { w_float }
  state.active_window = w_float
  state.monitors = {} -- avoid calling monitors-apply during reload test

  local windaase = require("hypr.windaase")
  windaase.setup({ aero_snap = true, snap_layouts = true, monitors = true })
  assert(#state.timers > 0, "live setup should schedule initial timers")
  local pre_reload_timers = state.timers
  state.timers = {}

  -- Simulate Omarchy bootstrap.lua clearing package.loaded["hypr.*"] on hyprctl reload
  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local windaase_reloaded = require("hypr.windaase")
  local rt = require("hypr.windaase.runtime")
  local old_gen = rt.generation()
  windaase_reloaded.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false })
  assert(rt.generation() == old_gen + 1, "reload setup must bump generation counter")

  -- Any lingering timers from the pre-reload module must exit without scheduling follow-up ticks
  state.timers = {}
  state.exec_cmds = {}
  for _, t in ipairs(pre_reload_timers) do
    t.fn()
  end
  assert(#state.timers == 0, "pre-reload tick timers must stop cleanly on generation mismatch")
  assert(#state.exec_cmds == 0, "pre-reload timers must not spawn commands after reload")
end

-- 7. omarchy-menu-keybindings dry-run noop stub skips IPC/timers and populates o.bind_commands
do
  local rt_dir = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
  local snap_file = rt_dir .. "/omarchy-windaase-snap.json"
  local alttab_file = rt_dir .. "/omarchy-windaase-alttab.json"
  local sentinel = '{"sentinel":true}\n'
  local f1 = assert(io.open(snap_file, "w"))
  f1:write(sentinel)
  f1:close()
  local f2 = assert(io.open(alttab_file, "w"))
  f2:write(sentinel)
  f2:close()

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local noop
  noop = setmetatable({}, {
    __index = function() return noop end,
    __call = function() return noop end,
  })
  local recorded_cmds = {}
  _G.hl = setmetatable({
    dsp = setmetatable({}, {
      __index = function(_, k)
        return setmetatable({}, {
          __index = function(_, k2)
            return function() return { kind = k .. "." .. k2 } end
          end,
          __call = function() return { kind = k } end,
        })
      end,
    }),
    bind = function() return noop end,
    unbind = function() end,
    get_config = function() return nil end,
  }, { __index = function() return noop end })
  _G.o = {
    bind_commands = recorded_cmds,
    rebind = function() end,
    workspace_mode = function() end,
  }

  local windaase = require("hypr.windaase")
  windaase.setup({
    aero_snap = true,
    snap_layouts = true,
    snap_resize = true,
    alt_tab = true,
    shortcuts = true,
    floating_only = false,
  })

  local expected_evals = {
    'show_desktop()',
    'minimize_others_or_restore()',
    'toggle_pin_active()',
    'toggle_snap_layouts()',
    'key_snap("left")',
    'key_snap("right")',
    'key_snap("up")',
    'key_snap("down")',
    'key_move_to_monitor("l")',
    'key_move_to_monitor("r")',
    'snap_resize(-1, "x")',
    'snap_resize(1, "x")',
    'snap_resize(-1, "y")',
    'snap_resize(1, "y")',
    'alt_tab_menu_switch(1)',
    'alt_tab_menu_switch(-1)',
  }
  local seen_calls = {}
  for _, cmd in pairs(recorded_cmds) do
    for _, suffix in ipairs(expected_evals) do
      if cmd:find(suffix, 1, true) then
        seen_calls[suffix] = true
      end
    end
  end
  for _, suffix in ipairs(expected_evals) do
    assert(seen_calls[suffix], "missing o.bind_commands entry for " .. suffix)
  end

  local r1 = assert(io.open(snap_file, "r"))
  assert(r1:read("*a") == sentinel, "dry-run stub must not overwrite live snap IPC file")
  r1:close()
  local r2 = assert(io.open(alttab_file, "r"))
  assert(r2:read("*a") == sentinel, "dry-run stub must not overwrite live alttab IPC file")
  r2:close()
  os.remove(snap_file)
  os.remove(alttab_file)
end

-- 8. alt_tab.menu_switch focuses next/previous MRU window (including minimized restore) cleanly
do
  local state = make_harness()
  local w1 = { address = "0x11", mapped = true, focus_history_id = 0, workspace = { id = 1, name = "1" }, monitor = state.monitors[1] }
  local w2 = { address = "0x22", mapped = true, focus_history_id = 1, workspace = { id = -99, name = "special:minimized" }, monitor = state.monitors[1] }
  state.windows = { w1, w2 }
  state.active_window = w1

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end
  local alt_tab = require("hypr.windaase.alt_tab")
  alt_tab.setup({ alt_tab = true })
  state.dispatches = {}

  assert(alt_tab.menu_switch(1) == true, "menu_switch should activate next window")
  local restored_min, focused_next = false, false
  for _, d in ipairs(state.dispatches) do
    if d._kind == "window.move" and d.workspace == "1" and d.window == w2 then
      restored_min = true
    end
    if d._kind == "focus" and d.window == "address:0x22" then
      focused_next = true
    end
  end
  assert(restored_min and focused_next, "menu_switch must restore minimized window and focus 0x22")
end

-- 9. window.open post-open asynchronous jump & XWayland 1x1 helper filtering
do
  local state, flush_timers, emit = make_harness()
  local dvi1 = {
    id = 1, name = "DVI-I-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0,
    reserved = { 0, 0, 0, 40 }, active_workspace = { id = 81 },
  }
  state.monitors = { dvi1 }
  state.active_monitor = dvi1
  state.workspaces = { { id = 81, name = "81", monitor = dvi1 } }
  state.active_workspace = state.workspaces[1]

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local snap = require("hypr.windaase.snap")
  snap.setup({ aero_snap = false, soft_maximize = true, auto_raise = false })

  local w_chrom = {
    address = "0x5593a8bbfcc0",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    tags = { "omarchy-floating-workspace" },
    workspace = state.workspaces[1],
    monitor = dvi1,
    at = { x = 362, y = 125 },
    size = { x = 1100, y = 734 },
  }
  local w_tiny_xw = {
    address = "0x111",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    xwayland = true,
    class = "",
    title = "",
    workspace = state.workspaces[1],
    monitor = dvi1,
    at = { x = -10, y = -10 },
    size = { x = 1, y = 1 },
  }
  state.windows = { w_chrom, w_tiny_xw }
  state.active_window = w_chrom
  state.timers = {}
  state.dispatches = {}

  emit("window.open", w_chrom)
  -- Simulate delayed SafeLinks / Chromium bounds jump before settle timers fire
  w_chrom.at = { x = -382, y = -88 }
  w_chrom.size = { x = 1946, y = 1014 }
  flush_timers()

  assert(
    w_chrom.at.x == 10 and w_chrom.at.y == 40 and w_chrom.size.x == 1900 and w_chrom.size.y == 990,
    string.format(
      "delayed post-open Chromium jump must clamp to (10,40) 1900x990, got (%d,%d) %dx%d",
      w_chrom.at.x, w_chrom.at.y, w_chrom.size.x, w_chrom.size.y
    )
  )

  state.dispatches = {}
  assert(snap.contain_window(w_tiny_xw, nil) == false, "1x1 nameless XWayland helper must be ignored")
  assert(#state.dispatches == 0, "ignored helper must not trigger window dispatches")
end

-- 10. Mid-session spontaneous Wayland popup jump via snap_layouts tick preserves last_normal_geom
do
  local state, flush_timers = make_harness()
  local dvi1 = {
    id = 1, name = "DVI-I-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0,
    reserved = { 0, 0, 0, 40 }, active_workspace = { id = 81 },
  }
  state.monitors = { dvi1 }
  state.active_monitor = dvi1
  state.workspaces = { { id = 81, name = "81", monitor = dvi1 } }
  state.active_workspace = state.workspaces[1]

  local w_chrom = {
    address = "0x5593a8bbfcc0",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    tags = { "omarchy-floating-workspace" },
    workspace = state.workspaces[1],
    monitor = dvi1,
    at = { x = 362, y = 125 },
    size = { x = 1100, y = 734 },
  }
  state.windows = { w_chrom }
  state.active_window = w_chrom

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local windaase = require("hypr.windaase")
  local snap = require("hypr.windaase.snap")
  windaase.setup({ aero_snap = true, snap_layouts = true, snap_resize = true, alt_tab = false, floating_only = false })
  -- Run initial setup timers + first 50 ms tick so prev_sample and last_normal_geom record (362, 125, 1100, 734)
  flush_timers()
  flush_timers()

  -- Simulate Google Translate popup jumping Chromium off-screen while cursor is stationary
  w_chrom.at = { x = -382, y = -88 }
  w_chrom.size = { x = 1946, y = 1014 }
  flush_timers()

  assert(
    w_chrom.at.x == 10 and w_chrom.at.y == 40 and w_chrom.size.x == 1900 and w_chrom.size.y == 990,
    string.format(
      "mid-session Chromium jump must clamp to (10,40) 1900x990, got (%d,%d) %dx%d",
      w_chrom.at.x, w_chrom.at.y, w_chrom.size.x, w_chrom.size.y
    )
  )

  -- Maximizing then restoring must restore the genuine pre-jump (362, 125, 1100, 734) geometry
  assert(snap.apply_snap(w_chrom, "maximize") == true)
  assert(snap.apply_snap(w_chrom, "restore") == true)
  assert(
    w_chrom.at.x == 362 and w_chrom.at.y == 125 and w_chrom.size.x == 1100 and w_chrom.size.y == 734,
    string.format(
      "last_normal_geom must preserve (362,125) 1100x734 across jump containment, got (%d,%d) %dx%d",
      w_chrom.at.x, w_chrom.at.y, w_chrom.size.x, w_chrom.size.y
    )
  )
end

-- 11. External URL activation (window.active) unminimizes special:minimized Chromium and contains it on DVI-I-1
do
  local state, flush_timers, emit = make_harness()
  local dvi1 = {
    id = 1, name = "DVI-I-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0,
    reserved = { 0, 0, 0, 40 }, active_workspace = { id = 81 },
  }
  state.monitors = { dvi1 }
  state.active_monitor = dvi1
  state.workspaces = {
    { id = 81, name = "81", monitor = dvi1 },
    { id = -98, name = "special:minimized", monitor = dvi1, visible = true },
  }
  state.active_workspace = state.workspaces[1]

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local snap = require("hypr.windaase.snap")
  snap.setup({ aero_snap = false, soft_maximize = true, auto_raise = true })

  local w_chrom = {
    address = "0x5593a8bbfcc0",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    tags = { "omarchy-floating-workspace", "omarchy-minimized-from-81" },
    workspace = state.workspaces[2],
    monitor = dvi1,
    at = { x = -382, y = -88 },
    size = { x = 1946, y = 1014 },
  }
  state.windows = { w_chrom }
  state.active_window = w_chrom
  state.dispatches = {}

  emit("window.active", w_chrom)

  assert(w_chrom.workspace.name == "81", "activated minimized window must move from special:minimized to active workspace 81")
  assert(#w_chrom.tags == 1 and w_chrom.tags[1] == "omarchy-floating-workspace", "minimized tag must be stripped on activation restore")
  assert(state.workspaces[2].visible == false, "special:minimized overlay must be hidden on activation restore")
  assert(
    w_chrom.at.x == 10 and w_chrom.at.y == 40 and w_chrom.size.x == 1900 and w_chrom.size.y == 990,
    string.format(
      "restored minimized Chromium must be contained to (10,40) 1900x990, got (%d,%d) %dx%d",
      w_chrom.at.x, w_chrom.at.y, w_chrom.size.x, w_chrom.size.y
    )
  )
  flush_timers()
end

-- 12. Focus-switch race: first tick after switching from Teams clamps already-jumped Chromium immediately
do
  local state, flush_timers = make_harness()
  local dvi1 = {
    id = 1, name = "DVI-I-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0,
    reserved = { 0, 0, 0, 40 }, active_workspace = { id = 81 },
  }
  state.monitors = { dvi1 }
  state.active_monitor = dvi1
  state.workspaces = { { id = 81, name = "81", monitor = dvi1 } }
  state.active_workspace = state.workspaces[1]

  local w_teams = {
    address = "0x5593a8d8e810",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    tags = { "omarchy-floating-workspace" },
    workspace = state.workspaces[1],
    monitor = dvi1,
    at = { x = 966, y = 40 },
    size = { x = 944, y = 990 },
  }
  local w_chrom = {
    address = "0x5593a8bbfcc0",
    floating = true,
    mapped = true,
    hidden = false,
    fullscreen = 0,
    tags = { "omarchy-floating-workspace" },
    workspace = state.workspaces[1],
    monitor = dvi1,
    at = { x = -382, y = -88 },
    size = { x = 1946, y = 1014 },
  }
  state.windows = { w_teams, w_chrom }
  state.active_window = w_teams

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local windaase = require("hypr.windaase")
  windaase.setup({ aero_snap = true, snap_layouts = true, snap_resize = true, alt_tab = false, floating_only = false })
  -- Run initial setup timers + first 50 ms tick while Teams is active (prev_sample tracks Teams)
  flush_timers()
  flush_timers()

  -- Switch active window directly to off-screen Chromium without emitting window.active first
  state.active_window = w_chrom
  flush_timers()

  assert(
    w_chrom.at.x == 10 and w_chrom.at.y == 40 and w_chrom.size.x == 1900 and w_chrom.size.y == 990,
    string.format(
      "first tick after focus switch must clamp off-screen Chromium immediately, got (%d,%d) %dx%d",
      w_chrom.at.x, w_chrom.at.y, w_chrom.size.x, w_chrom.size.y
    )
  )
end

-- 13. active_border_color applies #RRGGBB, none, and leaves theme untouched when empty
do
  local state = make_harness()
  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local windaase = require("hypr.windaase")
  assert(windaase.resolve_border_color_value("#22C55E") == "rgb(22c55e)")
  assert(windaase.resolve_border_color_value("none") == "rgba(00000000)")
  assert(windaase.resolve_border_color_value("") == nil)
  assert(windaase.resolve_border_color_value("bad") == nil)
  assert(windaase.resolve_border_color_value("#112233 45deg") == nil)
  assert(windaase.resolve_border_color_value("#111111 #222222 #333333 #444444 #555555 45deg") == nil)

  local grad2 = windaase.resolve_border_color_value("#F97316 #EC4899 135deg")
  assert(type(grad2) == "table" and grad2.angle == 135 and #grad2.colors == 2)
  assert(grad2.colors[1] == "rgb(f97316)" and grad2.colors[2] == "rgb(ec4899)")

  local grad3_default = windaase.resolve_border_color_value("#eab308 #f97316 #ef4444")
  assert(type(grad3_default) == "table" and grad3_default.angle == 45 and #grad3_default.colors == 3)

  local grad_wrap = windaase.resolve_border_color_value("#112233 #445566 360deg")
  assert(type(grad_wrap) == "table" and grad_wrap.angle == 0)

  windaase.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false, active_border_color = "#22c55e" })
  assert(state.config["general.col.active_border"] == "rgb(22c55e)")
  assert(state.config["group.col.border_active"] == "rgb(22c55e)")

  windaase.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false, active_border_color = "#f97316 #ec4899 90deg" })
  assert(type(state.config["general.col.active_border"]) == "table")
  assert(state.config["general.col.active_border"].angle == 90 and #state.config["general.col.active_border"].colors == 2)

  windaase.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false, active_border_color = "none" })
  assert(state.config["general.col.active_border"] == "rgba(00000000)")
  assert(state.config["group.col.border_active"] == "rgba(00000000)")

  state.config["general.col.active_border"] = "theme-gradient"
  windaase.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false, active_border_color = "" })
  assert(state.config["general.col.active_border"] == "theme-gradient", "empty active_border_color must leave theme border untouched")

  local found_emoji = false
  local found_files = false
  local found_minimize = false
  for _, rb in ipairs(state.rebinds) do
    if rb.keys == "SUPER + PERIOD" and type(rb.action) == "table" and rb.action.panel == "omarchy.emojis" then
      found_emoji = true
    elseif rb.keys == "SUPER + E" and type(rb.action) == "table" and rb.action.omarchy == "files" then
      found_files = true
    elseif rb.keys == "SUPER + M" then
      found_minimize = true
    end
  end
  assert(found_emoji, "shortcuts = true must bind SUPER + PERIOD to omarchy.emojis")
  assert(found_files, "shortcuts = true must bind SUPER + E to { omarchy = 'files' }")
  assert(found_minimize, "shortcuts = true must bind SUPER + M to minimize_window")

  -- AZERTY / keyboard.key("PERIOD") resolution maps PERIOD -> code:60 when Omarchy helper provides it
  package.loaded["default.hypr.keyboard"] = {
    key = function(sym) return sym == "PERIOD" and "code:60" or sym end,
  }
  state.rebinds = {}
  windaase.setup({ aero_snap = false, snap_layouts = false, snap_resize = false, alt_tab = false, shortcuts = true })
  local found_azerty_emoji = false
  for _, rb in ipairs(state.rebinds) do
    if rb.keys == "SUPER + code:60" and type(rb.action) == "table" and rb.action.panel == "omarchy.emojis" then
      found_azerty_emoji = true
      break
    end
  end
  package.loaded["default.hypr.keyboard"] = nil
  assert(found_azerty_emoji, "shortcuts = true must resolve PERIOD via default.hypr.keyboard when present")
end

-- 14. Direct minimize helper & Super+Down bypass omarchy-hyprland-window-minimize CLI
do
  local state = make_harness()
  local w_min = {
    address = "0xmin01",
    floating = true,
    mapped = true,
    pinned = false,
    fullscreen = 0,
    tags = { "omarchy-showdesktop-2", "custom-tag" },
    workspace = { id = 2, name = "2" },
    monitor = state.monitors[1],
    at = { x = 200, y = 150 },
    size = { x = 900, y = 600 },
  }
  state.workspaces = { { id = 2, name = "2" }, { id = -98, name = "special:minimized" } }
  state.active_workspace = state.workspaces[1]
  state.windows = { w_min }
  state.active_window = w_min

  for mod in pairs(package.loaded) do
    if mod == "hypr" or mod:sub(1, 5) == "hypr." then
      package.loaded[mod] = nil
    end
  end

  local snap = require("hypr.windaase.snap")
  snap.setup({ aero_snap = true, soft_maximize = true, auto_raise = false })
  snap.key_snap("down")

  assert(#state.exec_cmds == 0, "snap.key_snap('down') must minimize directly without shelling out to omarchy-hyprland-window-minimize")
  assert(w_min.workspace.name == "special:minimized", "snap.key_snap('down') must move unsnapped window to special:minimized")
  local focused_ws = false
  for _, d in ipairs(state.dispatches) do
    if d._kind == "focus" and d.workspace == "2" then
      focused_ws = true
    end
  end
  assert(focused_ws, "direct minimize must focus origin workspace 2")
end

print("ALL LUA MODULE TESTS PASSED")
