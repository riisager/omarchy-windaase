-- Optional floating-only lockdown for Windows-style workflows:
--   * Keeps all workspaces in Omarchy's floating mode (including accidental bar icon clicks)
--   * Rebinds Super+L to lock screen (Win+L) and unbinds tiling/layout-switch keys
-- Fully reversible on reload when floating_only = false.

local runtime = require("hypr.windaase.runtime")
local snap = require("hypr.windaase.snap")

local M = {}

local enabled = false
local orig_workspace_mode = nil
local hooks_registered = false
local sync_seq = 0
local refloat_pending = {}
local last_floating_geom = {}

local function helper_script_path()
  local home = os.getenv("HOME") or ""
  if home == "" then
    return nil
  end
  local path = home .. "/.config/omarchy/plugins/riisager.windaase/windaase-config.py"
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  f:close()
  return path
end

local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local content = f:read("*a")
  f:close()
  return content
end

local function schedule_sync_workspace_state(ws_id, no_toast)
  sync_seq = sync_seq + 1
  local seq = sync_seq
  local target_ws = ws_id ~= nil and tostring(ws_id) or nil
  local suppress_toast = no_toast == true
  runtime.timer(function()
    if not enabled or seq ~= sync_seq then
      return
    end
    local helper = helper_script_path()
    if not helper then
      return
    end
    local cmd = "python3 " .. runtime.shell_quote(helper) .. " enforce-floating-workspace"
    if target_ws and target_ws:match("^[1-9][0-9]*$") then
      cmd = cmd .. " " .. runtime.shell_quote(target_ws)
    end
    if suppress_toast then
      cmd = cmd .. " --no-toast"
    end
    hl.exec_cmd(cmd)
  end, { type = "oneshot", timeout = 150 })
end

function M.workspace_layouts_need_sync(state_home_override, workspaces_override, active_override)
  local state_home = state_home_override
  if type(state_home) ~= "string" or state_home == "" then
    state_home = os.getenv("XDG_STATE_HOME")
  end
  if type(state_home) ~= "string" or state_home == "" then
    local home = os.getenv("HOME") or ""
    if home == "" then
      return false
    end
    state_home = home .. "/.local/state"
  end

  local layouts_dir = state_home .. "/omarchy/workspace-layouts"
  local default_text = read_file(layouts_dir .. "/default.lua")
  if not default_text or not default_text:find('default = "floating"', 1, true) then
    return true
  end

  local checked = {}
  local function check_ws(ws)
    local n = tonumber(ws and ws.id)
    if not n or n < 1 or checked[n] then
      return false
    end
    checked[n] = true
    local text = read_file(layouts_dir .. "/" .. tostring(math.floor(n)) .. ".lua")
    return text ~= nil and not text:find('mode = "floating"', 1, true)
  end

  local workspaces = workspaces_override
  if workspaces == nil and type(hl) == "table" and type(hl.get_workspaces) == "function" then
    workspaces = hl.get_workspaces()
  end
  for _, ws in ipairs(workspaces or {}) do
    if check_ws(ws) then
      return true
    end
  end

  local active = active_override
  if active == nil and workspaces_override == nil and type(hl) == "table" and type(hl.get_active_workspace) == "function" then
    active = hl.get_active_workspace()
  end
  if check_ws(active) then
    return true
  end

  return false
end

local function ensure_workspace_floating(ws_id)
  local n = tonumber(ws_id)
  if not orig_workspace_mode or not n or n < 1 then
    return
  end
  pcall(orig_workspace_mode, { workspace = tostring(n), mode = "floating" })
end

local function install_workspace_mode_guard()
  if type(o) ~= "table" then
    return
  end
  if type(o.workspace_mode) ~= "function" then
    pcall(require, "default.hypr.workspace-modes")
  end
  if type(o.workspace_mode) ~= "function" then
    return
  end
  if orig_workspace_mode == nil then
    orig_workspace_mode = o.workspace_mode
  end
  o.workspace_mode = function(spec)
    if not enabled or type(spec) ~= "table" then
      return orig_workspace_mode(spec)
    end
    if spec.default ~= nil and spec.default ~= "floating" then
      orig_workspace_mode({ default = "floating" })
      schedule_sync_workspace_state(nil)
      return
    end
    if spec.workspace ~= nil and spec.mode ~= nil and spec.mode ~= "floating" then
      local ws_id = tostring(spec.workspace)
      orig_workspace_mode({ workspace = ws_id, mode = "floating" })
      schedule_sync_workspace_state(ws_id)
      return
    end
    return orig_workspace_mode(spec)
  end
end

local function restore_workspace_mode()
  if type(o) == "table" and orig_workspace_mode ~= nil then
    o.workspace_mode = orig_workspace_mode
  end
end

local function record_floating_geom(window)
  if not enabled or not window or not window.address or window.floating ~= true or window.mapped == false then
    return
  end
  if (window.fullscreen or 0) ~= 0 or not window.at or not window.size then
    return
  end
  if (window.size.x or 0) <= 0 or (window.size.y or 0) <= 0 then
    return
  end
  last_floating_geom[window.address] = {
    x = window.at.x,
    y = window.at.y,
    w = window.size.x,
    h = window.size.y,
  }
end

local function should_refloat(window)
  if not enabled or not window or window.floating ~= false or window.mapped == false then
    return false
  end
  if (window.fullscreen or 0) ~= 0 then
    return false
  end
  local ws_id = tonumber(window.workspace and window.workspace.id)
  return ws_id ~= nil and ws_id >= 1
end

local function ensure_window_floating(window)
  if not should_refloat(window) then
    return
  end
  local addr = window.address
  if not addr or refloat_pending[addr] then
    return
  end
  refloat_pending[addr] = true
  runtime.timer(function()
    refloat_pending[addr] = nil
    local cur = (hl.get_window and hl.get_window("address:" .. addr)) or window
    if should_refloat(cur) then
      hl.dispatch(hl.dsp.window.float({ action = "on", window = cur }))
      local saved = snap.get_normal_geom(addr) or last_floating_geom[addr]
      if saved then
        hl.dispatch(hl.dsp.window.resize({ x = saved.w, y = saved.h, relative = false, window = cur }))
        hl.dispatch(hl.dsp.window.move({ x = saved.x, y = saved.y, relative = false, window = cur }))
      end
    end
  end, { type = "oneshot", timeout = 1 })
end

local function ensure_all_windows_floating()
  for _, window in ipairs(hl.get_windows() or {}) do
    record_floating_geom(window)
    ensure_window_floating(window)
  end
end

function M.setup(opts)
  enabled = type(opts) == "table" and opts.floating_only == true
  refloat_pending = {}
  if not enabled then
    last_floating_geom = {}
    restore_workspace_mode()
    return
  end

  if runtime.is_live_compositor() then
    install_workspace_mode_guard()

    if orig_workspace_mode ~= nil then
      pcall(orig_workspace_mode, { default = "floating" })
      for _, ws in ipairs(hl.get_workspaces() or {}) do
        ensure_workspace_floating(ws and ws.id)
      end
      local active = hl.get_active_workspace and hl.get_active_workspace() or nil
      ensure_workspace_floating(active and active.id)
    end

    ensure_all_windows_floating()

    if M.workspace_layouts_need_sync() then
      schedule_sync_workspace_state(nil, true)
    end

    if not hooks_registered then
      hooks_registered = true
      hl.on("workspace.active", function(workspace)
        if not enabled then
          return
        end
        local ws_id = workspace and workspace.id
        if ws_id == nil then
          local active = hl.get_active_workspace()
          ws_id = active and active.id
        end
        ensure_workspace_floating(ws_id)
      end)
      hl.on("window.open", function(window)
        if enabled and window then
          record_floating_geom(window)
          ensure_window_floating(window)
        end
      end)
      hl.on("window.update_state", function(window)
        if not enabled then
          return
        end
        if window then
          record_floating_geom(window)
          ensure_window_floating(window)
        else
          ensure_all_windows_floating()
        end
      end)
      hl.on("window.active", function(window)
        if enabled and window then
          record_floating_geom(window)
          ensure_window_floating(window)
        end
      end)
      hl.on("window.destroy", function(window)
        if window and window.address then
          last_floating_geom[window.address] = nil
          refloat_pending[window.address] = nil
        end
      end)
    end
  end

  -- Windows-style Win+L locks screen; disable accidental tiling/layout-switch keys.
  o.rebind("SUPER + L", "Lock system", "omarchy-system-lock")
  local tiling_binds = {
    "SUPER + ALT + L",
    "SUPER + T",
    "SUPER + J",
    "SUPER + CTRL + F",
    "SUPER + G",
    "XF86Display",
  }
  if type(opts) == "table" and opts.shortcuts == false then
    tiling_binds[#tiling_binds + 1] = "SUPER + P"
  end
  for _, keys in ipairs(tiling_binds) do
    pcall(hl.unbind, keys)
  end
end

return M
