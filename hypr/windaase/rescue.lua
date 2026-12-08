-- Multi-monitor window relocation, off-screen/dock rescue, Wayland popup-jump
-- containment, and minimized-window activation recovery for hypr.windaase.snap.

local geometry = require("hypr.windaase.geometry")
local runtime = require("hypr.windaase.runtime")
local show_desktop = require("hypr.windaase.show_desktop")

local M = {}

local ctx = {
  state = {},
  options = { gap_out = 8, gap_in = 8, soft_maximize = true },
  is_soft_maximized = nil,
  on_before_snap = nil,
  is_dragging_fn = nil,
}
local rescue_seq = 0

function M.configure(new_ctx)
  if type(new_ctx) ~= "table" then
    return
  end
  for k, v in pairs(new_ctx) do
    ctx[k] = v
  end
end

local function remap_restore_geom(addr, border, titlebar, src_area, dst_area)
  local saved = ctx.state.snap_restore_geom[addr]
  if not saved then
    return
  end
  local saved_outer = {
    x = saved.x - border,
    y = saved.y - border - titlebar,
    w = saved.w + border * 2,
    h = saved.h + border * 2 + titlebar,
  }
  local remapped_outer = nil
  if src_area then
    remapped_outer = geometry.map_rect_between_areas(saved_outer, src_area, dst_area, nil, nil)
  elseif geometry.rect_needs_rescue(saved_outer, dst_area) then
    remapped_outer = geometry.rescue_rect_to_area(saved_outer, dst_area, nil, nil, nil)
  end
  if remapped_outer then
    ctx.state.snap_restore_geom[addr] = {
      x = remapped_outer.x + border,
      y = remapped_outer.y + border + titlebar,
      w = math.max(120, remapped_outer.w - border * 2),
      h = math.max(120, remapped_outer.h - border * 2 - titlebar),
    }
  end
end

local function apply_relocated_state(addr, dst_rect, border, titlebar, preserve_normal)
  if dst_rect.mode == "maximize" then
    ctx.state.snap_current_zone[addr] = "maximize"
    ctx.state.snap_custom_zone[addr] = nil
  elseif dst_rect.mode == "float" and (preserve_normal ~= true or ctx.state.last_normal_geom[addr] == nil) then
    ctx.state.last_normal_geom[addr] = {
      x = dst_rect.x + border,
      y = dst_rect.y + border + titlebar,
      w = math.max(120, dst_rect.w - border * 2),
      h = math.max(120, dst_rect.h - border * 2 - titlebar),
    }
  end
end

local function geom_sig(w)
  if not w or not w.at or not w.size then
    return ""
  end
  return string.format("%d:%d:%d:%d", w.at.x, w.at.y, w.size.x, w.size.y)
end

local function place_relocated_window(window, dst_mon, dst_area, src_area, dst_rect, border, titlebar, preserve_normal)
  local addr = window.address
  local ws = window.workspace
  if ctx.on_before_snap then
    local act = hl.get_active_window()
    if act and act.address == addr then
      ctx.on_before_snap(6)
    end
  end

  remap_restore_geom(addr, border, titlebar, src_area, dst_area)

  local need_monitor_move = not window.monitor or window.monitor.name ~= dst_mon.name
  local ws_id = ws and tonumber(ws.id) or -1
  local ws_mon = (ws and ws.monitor and ws.monitor.name) or ""
  local target_ws_id = (ws_id >= 1 and ws_mon == dst_mon.name) and ws_id
    or (dst_mon.active_workspace and tonumber(dst_mon.active_workspace.id))
    or -1
  local function move_window_silent(w_target)
    if target_ws_id >= 1 then
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(target_ws_id), follow = false, window = w_target }))
    else
      hl.dispatch(hl.dsp.window.move({ monitor = dst_mon.name, window = w_target }))
    end
  end

  if (window.fullscreen or 0) == 1 then
    if not ctx.options.soft_maximize then
      if need_monitor_move then
        move_window_silent(window)
        return true
      end
      return false
    end
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
  end

  if need_monitor_move then
    move_window_silent(window)
  end

  local target = hl.get_window("address:" .. addr) or window
  geometry.place_window_in_outer_rect(target, dst_rect.x, dst_rect.y, dst_rect.w, dst_rect.h)
  apply_relocated_state(addr, dst_rect, border, titlebar, preserve_normal)
  return true
end

function M.move_to_monitor(window, direction)
  if not window or not window.floating then
    return false
  end

  local src_mon = window.monitor or hl.get_active_monitor()
  local dst_mon = geometry.pick_adjacent_monitor(hl.get_monitors(), src_mon and src_mon.name, direction)
  if not dst_mon or (src_mon and dst_mon.name == src_mon.name) then
    return false
  end

  if ctx.on_before_snap then
    ctx.on_before_snap(6)
  end

  local addr = window.address
  if (window.fullscreen or 0) == 2 then
    hl.dispatch(hl.dsp.window.move({ monitor = dst_mon.name, window = window }))
    return true
  end

  local src_area = geometry.get_work_area(src_mon, ctx.options.gap_out, ctx.options.gap_in)
  local dst_area = geometry.get_work_area(dst_mon, ctx.options.gap_out, ctx.options.gap_in)
  if not src_area or not dst_area then
    return false
  end

  local border, titlebar = geometry.get_window_frame_insets(window)
  local outer = geometry.window_outer_rect(window, border, titlebar)
  local zone_name = ctx.state.snap_current_zone[addr]
  if not zone_name and ((ctx.is_soft_maximized and ctx.is_soft_maximized(window, src_area)) or (window.fullscreen or 0) == 1) then
    zone_name = "maximize"
  end
  local custom_zone = ctx.state.snap_custom_zone[addr]

  local dst_rect = geometry.map_rect_between_areas(outer, src_area, dst_area, zone_name, custom_zone)
  if not dst_rect then
    return false
  end

  remap_restore_geom(addr, border, titlebar, src_area, dst_area)

  if (window.fullscreen or 0) == 1 then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
  end

  hl.dispatch(hl.dsp.window.move({ monitor = dst_mon.name, window = window }))
  local moved = (addr and hl.get_window("address:" .. addr)) or window
  geometry.place_window_in_outer_rect(moved, dst_rect.x, dst_rect.y, dst_rect.w, dst_rect.h)
  hl.dispatch(hl.dsp.focus({ window = moved }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = moved }))

  apply_relocated_state(addr, dst_rect, border, titlebar)
  return true
end

-- Reposition a floating window that is stranded off-screen (e.g. after dock/undock or sleep) onto its active monitor.
function M.rescue_window(window, monitors_opt, rescue_opts)
  if not window or not window.address or not window.floating then
    return false
  end
  if window.mapped == false or window.hidden == true or (window.fullscreen or 0) == 2 then
    return false
  end
  local ws = window.workspace
  if ws then
    local ws_name = type(ws.name) == "string" and ws.name or ""
    local ws_id = tonumber(ws.id)
    if ws_name:match("^special:") or (ws_id and ws_id < 1) then
      return false
    end
  end
  if ctx.is_dragging_fn and ctx.is_dragging_fn() then
    return false
  end

  local monitors = monitors_opt or hl.get_monitors()
  local dst_mon = geometry.resolve_active_monitor_for_window(window, monitors, hl.get_active_monitor())
  if not dst_mon then
    return false
  end
  local dst_area = geometry.get_work_area(dst_mon, ctx.options.gap_out, ctx.options.gap_in)
  if not dst_area then
    return false
  end

  local border, titlebar = geometry.get_window_frame_insets(window)
  local outer = geometry.window_outer_rect(window, border, titlebar)
  local check_oversize = not (rescue_opts and rescue_opts.only_unreachable)
  if not outer or not geometry.rect_needs_rescue(outer, dst_area, check_oversize) then
    return false
  end

  local addr = window.address
  local src_mon = geometry.find_containing_monitor(outer, monitors, dst_mon.name)
  local src_area = src_mon and geometry.get_work_area(src_mon, ctx.options.gap_out, ctx.options.gap_in) or nil
  local zone_name = ctx.state.snap_current_zone[addr]
  if not zone_name and (window.fullscreen or 0) == 1 then
    zone_name = "maximize"
  end
  local dst_rect = geometry.rescue_rect_to_area(outer, dst_area, zone_name, ctx.state.snap_custom_zone[addr], src_area)
  if not dst_rect then
    return false
  end

  return place_relocated_window(window, dst_mon, dst_area, src_area, dst_rect, border, titlebar, false)
end

function M.contain_window(window)
  if not geometry.is_manageable_floating_window(window) or not window.address then
    return false
  end
  if ctx.is_dragging_fn and ctx.is_dragging_fn() then
    return false
  end

  local monitors = hl.get_monitors()
  local dst_mon = geometry.resolve_active_monitor_for_window(window, monitors, hl.get_active_monitor())
  if not dst_mon then
    return false
  end
  local dst_area = geometry.get_work_area(dst_mon, ctx.options.gap_out, ctx.options.gap_in)
  if not dst_area then
    return false
  end

  local border, titlebar = geometry.get_window_frame_insets(window)
  local outer = geometry.window_outer_rect(window, border, titlebar)
  if not outer then
    return false
  end

  local addr = window.address
  if ctx.state.user_allow_overflow[addr] then
    if not geometry.rect_needs_rescue(outer, dst_area, true)
      and outer.y >= (dst_area.max_y or dst_area.y or 0) - 4 then
      return false
    end
  end

  local dst_rect = geometry.contain_rect_in_area(outer, dst_area, ctx.state.snap_current_zone[addr])
  if not dst_rect then
    ctx.state.contain_guard[addr] = nil
    return false
  end

  local cur_sig = geom_sig(window)
  local target_sig = string.format("%d:%d:%d:%d", dst_rect.x, dst_rect.y, dst_rect.w, dst_rect.h)
  local guard = ctx.state.contain_guard[addr]
  if guard and guard.target_sig == target_sig and (cur_sig == guard.pre_sig or cur_sig == guard.post_sig) and guard.count >= 2 then
    return false
  end

  local ok = place_relocated_window(window, dst_mon, dst_area, nil, dst_rect, border, titlebar, true)
  if ok then
    ctx.state.user_allow_overflow[addr] = nil
    local after = hl.get_window("address:" .. addr)
    local post_sig = geom_sig(after)
    local next_count = (guard and guard.target_sig == target_sig) and (guard.count + 1) or 1
    ctx.state.contain_guard[addr] = {
      target_sig = target_sig,
      pre_sig = cur_sig,
      post_sig = post_sig,
      count = next_count,
    }
  end
  return ok
end

function M.unminimize_activated_window(window, target_mon_opt)
  local addr = window and window.address
  local ws = window and window.workspace
  if not addr or not ws or ws.name ~= "special:minimized" or ctx.state.unminimizing[addr] then
    return false
  end

  ctx.state.unminimizing[addr] = true
  local m = target_mon_opt or hl.get_active_monitor()
  local target_ws = m and m.active_workspace and tonumber(m.active_workspace.id) or -1
  if target_ws < 1 then
    for _, tag in ipairs(window.tags or {}) do
      local origin = tostring(tag):match("^omarchy%-minimized%-from%-(%d+)$")
      if origin and tonumber(origin) >= 1 then
        target_ws = tonumber(origin)
        break
      end
    end
  end
  if target_ws < 1 then
    local aws = hl.get_active_workspace()
    target_ws = aws and tonumber(aws.id) or -1
  end
  if target_ws < 1 then
    ctx.state.unminimizing[addr] = nil
    return false
  end

  show_desktop.restore_windows({ window }, target_ws)

  local min_ws = hl.get_workspace and hl.get_workspace("special:minimized") or nil
  if min_ws and min_ws.visible and hl.dsp and hl.dsp.workspace and hl.dsp.workspace.toggle_special then
    pcall(hl.dispatch, hl.dsp.workspace.toggle_special("minimized"))
  end

  local cur = hl.get_window("address:" .. addr) or window
  ctx.state.user_allow_overflow[addr] = nil
  if not M.contain_window(cur) then
    M.rescue_window(cur)
  end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. addr }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. addr }))

  for _, delay in ipairs({ 40, 220 }) do
    runtime.timer(function()
      if delay == 40 then
        ctx.state.unminimizing[addr] = nil
      end
      local w = hl.get_window("address:" .. addr)
      if w then
        M.contain_window(w)
      end
    end, { type = "oneshot", timeout = delay })
  end
  return true
end

function M.rescue_offscreen_windows()
  if ctx.is_dragging_fn and ctx.is_dragging_fn() then
    return 0
  end
  local prev_active = hl.get_active_window()
  local prev_addr = prev_active and prev_active.address or nil
  local monitors = hl.get_monitors()
  local rescued = 0
  for _, w in ipairs(hl.get_windows()) do
    if M.rescue_window(w, monitors) then
      rescued = rescued + 1
    end
  end
  if rescued > 0 and prev_addr then
    local cur_active = hl.get_active_window()
    if (not cur_active or cur_active.address ~= prev_addr) and hl.get_window("address:" .. prev_addr) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. prev_addr }))
    end
  end
  return rescued
end

function M.schedule_rescue()
  rescue_seq = rescue_seq + 1
  local seq = rescue_seq
  for _, delay in ipairs({ 300, 1100 }) do
    runtime.timer(function()
      if seq == rescue_seq then
        M.rescue_offscreen_windows()
      end
    end, { type = "oneshot", timeout = delay })
  end
end

return M
