-- Windows-style Aero Snap, soft-maximize (without Hyprland's fullscreen=1 click lock),
-- and automatic z-order raising when focusing floating windows.

local geometry = require("hypr.windaase.geometry")
local rescue = require("hypr.windaase.rescue")
local runtime = require("hypr.windaase.runtime")
local show_desktop = require("hypr.windaase.show_desktop")

local M = {}

local snap_restore_geom = {}
local snap_current_zone = {}
local snap_custom_zone = {}
local last_normal_geom = {}
local open_guard = {}
local open_seq = 0
local title_seq = {}
local activate_seq = {}
local contain_guard = {}
local user_allow_overflow = {}
local unminimizing = {}

local state = {
  snap_restore_geom = snap_restore_geom,
  snap_current_zone = snap_current_zone,
  snap_custom_zone = snap_custom_zone,
  last_normal_geom = last_normal_geom,
  contain_guard = contain_guard,
  user_allow_overflow = user_allow_overflow,
  unminimizing = unminimizing,
}

local options = {
  aero_snap = true,
  soft_maximize = true,
  auto_raise = true,
  gap_out = 8,
  gap_in = 8,
}

local on_before_snap = nil
local on_after_snap = nil
local is_dragging_fn = nil
local hooks_registered = false

local function work_area_for_window(window)
  local m = (window and window.monitor) or hl.get_active_monitor()
  return geometry.get_work_area(m, options.gap_out, options.gap_in)
end

function M.is_soft_maximized(window, area)
  if not window then
    return false
  end
  if snap_current_zone[window.address] == "maximize" then
    return true
  end
  if area and (window.fullscreen or 0) == 0 then
    return window.size.x >= area.max_w - 24 and window.size.y >= area.max_h - 60
  end
  return false
end

function M.record_normal_geom(window)
  if not window or not window.floating or (window.fullscreen or 0) ~= 0 then
    return
  end
  local area = work_area_for_window(window)
  local border, titlebar = geometry.get_window_frame_insets(window)
  local outer = geometry.window_outer_rect(window, border, titlebar)
  if outer and area and (geometry.rect_overflows_area(outer, area, 8) or geometry.rect_needs_rescue(outer, area, true)) then
    return
  end
  if not M.is_soft_maximized(window, area) then
    last_normal_geom[window.address] = {
      x = window.at.x,
      y = window.at.y,
      w = window.size.x,
      h = window.size.y,
    }
  end
end

function M.get_normal_geom(addr)
  return addr and last_normal_geom[addr] or nil
end

function M.clear_restore_state(addr)
  if addr then
    snap_current_zone[addr] = nil
    snap_custom_zone[addr] = nil
    snap_restore_geom[addr] = nil
    open_guard[addr] = nil
    contain_guard[addr] = nil
    user_allow_overflow[addr] = nil
  end
end

function M.mark_user_overflow(addr, allowed)
  if addr then
    user_allow_overflow[addr] = allowed and true or nil
  end
end

local function ensure_window_on_monitor(window, m)
  if not window or not m then
    return window
  end
  if not window.monitor or window.monitor.name ~= m.name then
    local addr = window.address
    hl.dispatch(hl.dsp.window.move({ monitor = m.name, window = window }))
    return (addr and hl.get_window("address:" .. addr)) or window
  end
  return window
end

function M.apply_snap(window, zone, target_mon)
  if not window or not window.floating then
    return false
  end

  local m = target_mon or (window and window.monitor) or hl.get_active_monitor()
  local area = geometry.get_work_area(m, options.gap_out, options.gap_in)
  if not m or not area then
    return false
  end

  if on_before_snap then
    on_before_snap(6)
  end

  local addr = window.address
  open_guard[addr] = nil
  contain_guard[addr] = nil
  user_allow_overflow[addr] = nil
  activate_seq[addr] = nil
  if zone ~= "restore" then
    window = ensure_window_on_monitor(window, m)
  end

  if zone == "maximize" then
    if not snap_restore_geom[addr] then
      if (window.fullscreen or 0) == 0 and not M.is_soft_maximized(window, area) then
        snap_restore_geom[addr] = { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
      elseif last_normal_geom[addr] then
        snap_restore_geom[addr] = last_normal_geom[addr]
      end
    end

    if options.soft_maximize then
      if (window.fullscreen or 0) == 1 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
      end
      geometry.place_window_in_outer_rect(window, area.max_x, area.max_y, area.max_w, area.max_h)
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
    elseif (window.fullscreen or 0) ~= 1 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = window }))
    end

    snap_current_zone[addr] = "maximize"
    snap_custom_zone[addr] = nil
    return true
  end

  if zone == "restore" then
    if (window.fullscreen or 0) ~= 0 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
    end
    local saved = snap_restore_geom[addr] or last_normal_geom[addr]
    if saved then
      hl.dispatch(hl.dsp.window.resize({ x = saved.w, y = saved.h, relative = false, window = window }))
      hl.dispatch(hl.dsp.window.move({ x = saved.x, y = saved.y, relative = false, window = window }))
    else
      hl.dispatch(hl.dsp.window.resize({
        x = math.min(1100, math.floor(area.w * 0.68)),
        y = math.min(760, math.floor(area.h * 0.75)),
        relative = false,
        window = window,
      }))
      hl.dispatch(hl.dsp.window.center({ window = window }))
    end
    snap_restore_geom[addr] = nil
    snap_current_zone[addr] = nil
    snap_custom_zone[addr] = nil
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
    return true
  end

  if (window.fullscreen or 0) ~= 0 then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
  elseif not snap_restore_geom[addr] then
    snap_restore_geom[addr] = { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
  end

  local half_w = math.floor((area.w - area.gap) / 2)
  local half_h = math.floor((area.h - area.gap) / 2)
  local tx, ty, tw, th = area.x, area.y, area.w, area.h

  if zone == "left" then
    tw = half_w
  elseif zone == "right" then
    tx = area.x + half_w + area.gap
    tw = half_w
  elseif zone == "top" then
    th = half_h
  elseif zone == "bottom" then
    ty = area.y + half_h + area.gap
    th = half_h
  elseif zone == "top-left" then
    tw, th = half_w, half_h
  elseif zone == "top-right" then
    tx = area.x + half_w + area.gap
    tw, th = half_w, half_h
  elseif zone == "bottom-left" then
    ty = area.y + half_h + area.gap
    tw, th = half_w, half_h
  elseif zone == "bottom-right" then
    tx = area.x + half_w + area.gap
    ty = area.y + half_h + area.gap
    tw, th = half_w, half_h
  end

  geometry.place_window_in_outer_rect(window, tx, ty, tw, th)
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  snap_current_zone[addr] = zone
  snap_custom_zone[addr] = nil
  if on_after_snap and (zone == "left" or zone == "right") then
    local zone_spec = zone == "left"
      and { rx = 0, ry = 0, rw = 0.5, rh = 1.0, max = false }
      or { rx = 0.5, ry = 0, rw = 0.5, rh = 1.0, max = false }
    on_after_snap(window, m, zone_spec)
  end
  return true
end

function M.apply_snap_zone(window, m, z, orig_geom, skip_after_snap)
  if not window or not window.floating or not m or not z then
    return false
  end

  if on_before_snap then
    on_before_snap(6)
  end

  local addr = window.address
  open_guard[addr] = nil
  contain_guard[addr] = nil
  user_allow_overflow[addr] = nil
  activate_seq[addr] = nil
  if orig_geom and not snap_restore_geom[addr] then
    snap_restore_geom[addr] = orig_geom
  elseif not snap_restore_geom[addr] and (window.fullscreen or 0) == 0 then
    snap_restore_geom[addr] = { x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y }
  end

  window = ensure_window_on_monitor(window, m)

  if z.max then
    if options.soft_maximize then
      if (window.fullscreen or 0) ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
      end
      local area = geometry.get_work_area(m, options.gap_out, options.gap_in)
      geometry.place_window_in_outer_rect(window, area.max_x, area.max_y, area.max_w, area.max_h)
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
    elseif (window.fullscreen or 0) ~= 1 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = window }))
    end
    snap_current_zone[addr] = "maximize"
    snap_custom_zone[addr] = nil
    return true
  end

  if (window.fullscreen or 0) ~= 0 then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = window }))
  end
  local area = geometry.get_work_area(m, options.gap_out, options.gap_in)
  local rect = geometry.zone_rect_in_area(area, z)
  geometry.place_window_in_outer_rect(window, rect.x, rect.y, rect.w, rect.h)
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  snap_current_zone[addr] = "custom"
  snap_custom_zone[addr] = { rx = z.rx, ry = z.ry, rw = z.rw, rh = z.rh, max = z.max == true }
  if on_after_snap and not skip_after_snap then
    on_after_snap(window, m, z)
  end
  return true
end

function M.apply_edge_snap_for_drag(w, start, c)
  if not w or not w.floating or not c then
    return
  end
  local m = geometry.get_monitor_at(c.x, c.y)
  local area = m and geometry.get_work_area(m, options.gap_out, options.gap_in)
  if not m or not area then
    return
  end

  local zone = options.aero_snap
    and geometry.detect_drag_edge_zone(c.x, c.y, area, hl.get_monitors(), m.name)
    or nil

  if zone then
    open_guard[w.address] = nil
    contain_guard[w.address] = nil
    if not snap_restore_geom[w.address] then
      snap_restore_geom[w.address] = {
        x = start.x,
        y = start.y,
        w = math.min(start.w, area.w),
        h = math.min(start.h, area.h),
      }
    end
    M.apply_snap(w, zone, m)
    return
  end

  M.clear_restore_state(w.address)
  local border, titlebar = geometry.get_window_frame_insets(w)
  local outer = geometry.window_outer_rect(w, border, titlebar)
  local clamped = geometry.clamp_free_drop_rect(outer, area)
  if clamped then
    user_allow_overflow[w.address] = nil
    if on_before_snap then
      on_before_snap(6)
    end
    w = ensure_window_on_monitor(w, m)
    geometry.place_window_in_outer_rect(w, clamped.x, clamped.y, clamped.w, clamped.h)
  elseif outer and geometry.rect_overflows_area(outer, area, 4) then
    user_allow_overflow[w.address] = true
  end
end

local function convert_native_maximize(addr)
  local target = nil
  for _, w in ipairs(hl.get_windows()) do
    if w.address == addr then
      target = w
      break
    end
  end
  if not target or not target.floating or (target.fullscreen or 0) ~= 1 then
    return
  end
  if not geometry.has_floating_workspace_tag(target) then
    return
  end

  local was_soft_max = M.is_soft_maximized(target, work_area_for_window(target))
  if on_before_snap then
    on_before_snap(6)
  end
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = target }))

  if was_soft_max then
    M.apply_snap(target, "restore")
  else
    if not snap_restore_geom[addr] and last_normal_geom[addr] then
      snap_restore_geom[addr] = last_normal_geom[addr]
    end
    M.apply_snap(target, "maximize")
  end
end

M.move_to_monitor = rescue.move_to_monitor
M.rescue_window = rescue.rescue_window
M.contain_window = rescue.contain_window
M.rescue_offscreen_windows = rescue.rescue_offscreen_windows

rescue.configure({
  state = state,
  options = options,
  is_soft_maximized = M.is_soft_maximized,
})

function M.key_snap(dir)
  local w = hl.get_active_window()
  if not w or not w.floating then
    local focus_dir = ({ left = "l", right = "r", up = "u", down = "d" })[dir]
    if focus_dir then
      hl.dispatch(hl.dsp.focus({ direction = focus_dir }))
    end
    return
  end

  local cur = snap_current_zone[w.address]
  if dir == "left" then
    if cur == "top" then
      M.apply_snap(w, "top-left")
    elseif cur == "bottom" then
      M.apply_snap(w, "bottom-left")
    elseif cur == "right" then
      M.apply_snap(w, "restore")
    else
      M.apply_snap(w, "left")
    end
  elseif dir == "right" then
    if cur == "top" then
      M.apply_snap(w, "top-right")
    elseif cur == "bottom" then
      M.apply_snap(w, "bottom-right")
    elseif cur == "left" then
      M.apply_snap(w, "restore")
    else
      M.apply_snap(w, "right")
    end
  elseif dir == "up" then
    if cur == "left" then
      M.apply_snap(w, "top-left")
    elseif cur == "right" then
      M.apply_snap(w, "top-right")
    elseif cur == "bottom-left" then
      M.apply_snap(w, "left")
    elseif cur == "bottom-right" then
      M.apply_snap(w, "right")
    else
      M.apply_snap(w, "maximize")
    end
  elseif dir == "down" then
    if (w.fullscreen or 0) ~= 0 or M.is_soft_maximized(w, work_area_for_window(w)) then
      M.apply_snap(w, "restore")
    elseif cur == "top-left" then
      M.apply_snap(w, "left")
    elseif cur == "top-right" then
      M.apply_snap(w, "right")
    elseif cur == "left" then
      M.apply_snap(w, "bottom-left")
    elseif cur == "right" then
      M.apply_snap(w, "bottom-right")
    elseif cur then
      M.apply_snap(w, "restore")
    else
      show_desktop.minimize_window(w)
    end
  end
end

function M.key_move_to_monitor(dir)
  local w = hl.get_active_window()
  if w and w.floating then
    M.move_to_monitor(w, dir)
  else
    hl.dispatch(hl.dsp.window.swap({ direction = dir }))
  end
end

function M.setup(opts, before_snap_cb, after_snap_cb, is_dragging_cb)
  options.aero_snap = opts.aero_snap ~= false
  options.soft_maximize = opts.soft_maximize ~= false
  options.auto_raise = opts.auto_raise ~= false
  options.gap_out = opts.gap_out or 8
  options.gap_in = opts.gap_in or 8
  on_before_snap = before_snap_cb
  on_after_snap = after_snap_cb
  is_dragging_fn = is_dragging_cb
  rescue.configure({
    state = state,
    options = options,
    is_soft_maximized = M.is_soft_maximized,
    on_before_snap = before_snap_cb,
    is_dragging_fn = is_dragging_cb,
  })

  if runtime.is_live_compositor() then
    if not hooks_registered then
      hooks_registered = true

      hl.on("window.destroy", function(window)
        if not window or not window.address then
          return
        end
        snap_restore_geom[window.address] = nil
        snap_current_zone[window.address] = nil
        snap_custom_zone[window.address] = nil
        last_normal_geom[window.address] = nil
        open_guard[window.address] = nil
        title_seq[window.address] = nil
        activate_seq[window.address] = nil
        contain_guard[window.address] = nil
        user_allow_overflow[window.address] = nil
        unminimizing[window.address] = nil
      end)

      hl.on("window.open", function(window)
        local addr = window and window.address
        if not addr then
          return
        end
        open_seq = open_seq + 1
        local seq = open_seq
        open_guard[addr] = seq
        for _, delay in ipairs({ 40, 220, 650, 1500 }) do
          runtime.timer(function()
            if open_guard[addr] ~= seq then
              return
            end
            local cur = hl.get_window("address:" .. addr)
            if cur then
              M.contain_window(cur)
            end
            if delay == 1500 and open_guard[addr] == seq then
              open_guard[addr] = nil
            end
          end, { type = "oneshot", timeout = delay })
        end
      end)

      hl.on("window.title", function(window)
        local addr = window and window.address
        if not addr then
          return
        end
        local seq = (title_seq[addr] or 0) + 1
        title_seq[addr] = seq
        runtime.timer(function()
          if title_seq[addr] ~= seq then
            return
          end
          local cur = hl.get_window("address:" .. addr)
          if not cur then
            return
          end
          if not M.contain_window(cur) then
            M.rescue_window(cur)
          end
        end, { type = "oneshot", timeout = 120 })
      end)

      hl.on("window.active", function(window)
        if window and window.workspace and window.workspace.name == "special:minimized" then
          rescue.unminimize_activated_window(window)
          return
        end
        if not window or not window.floating then
          return
        end
        if (window.fullscreen or 0) ~= 2 and (M.contain_window(window) or M.rescue_window(window, nil, { only_unreachable = true })) then
          window = (window.address and hl.get_window("address:" .. window.address)) or window
        end
        if window.address and (window.fullscreen or 0) ~= 2 then
          local addr = window.address
          local seq = (activate_seq[addr] or 0) + 1
          activate_seq[addr] = seq
          runtime.timer(function()
            if activate_seq[addr] ~= seq then
              return
            end
            local cur = hl.get_window("address:" .. addr)
            if cur then
              M.contain_window(cur)
            end
          end, { type = "oneshot", timeout = 120 })
        end
        if not options.auto_raise or window.pinned or (window.fullscreen or 0) ~= 0 then
          return
        end
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
      end)

      hl.on("workspace.special_active", function(ws, mon)
        if ws and ws.name == "special:minimized" then
          local act = hl.get_active_window()
          if act and act.workspace and act.workspace.name == "special:minimized" then
            rescue.unminimize_activated_window(act, mon)
          end
        end
      end)

      hl.on("window.fullscreen", function(window)
        if not options.soft_maximize then
          return
        end
        if not window or not window.floating or (window.fullscreen or 0) ~= 1 then
          return
        end
        local addr = window.address
        runtime.timer(function()
          convert_native_maximize(addr)
        end, { type = "oneshot", timeout = 5 })
      end)

      hl.on("monitor.added", rescue.schedule_rescue)
      hl.on("monitor.removed", rescue.schedule_rescue)
      hl.on("monitor.layout_changed", rescue.schedule_rescue)
      hl.on("workspace.move_to_monitor", rescue.schedule_rescue)
      hl.on("window.move_to_workspace", function(window)
        local addr = window and window.address
        if not addr then
          return
        end
        runtime.timer(function()
          local cur = hl.get_window("address:" .. addr)
          if cur and not M.rescue_window(cur) and geometry.is_manageable_floating_window(cur) then
            local mons = hl.get_monitors()
            local dst_mon = geometry.resolve_active_monitor_for_window(cur, mons, hl.get_active_monitor())
            local dst_area = dst_mon and geometry.get_work_area(dst_mon, options.gap_out, options.gap_in)
            local border, titlebar = geometry.get_window_frame_insets(cur)
            local outer = geometry.window_outer_rect(cur, border, titlebar)
            if dst_mon and dst_area and outer and geometry.rect_overflows_area(outer, dst_area, 4) then
              if not geometry.find_containing_monitor(outer, mons, dst_mon.name) then
                M.contain_window(cur)
              end
            end
          end
        end, { type = "oneshot", timeout = 30 })
      end)
    end

    rescue.schedule_rescue()

    if options.soft_maximize then
      runtime.timer(function()
        for _, w in ipairs(hl.get_windows()) do
          if w.floating and (w.fullscreen or 0) == 1 and geometry.has_floating_workspace_tag(w) then
            convert_native_maximize(w.address)
          end
        end
      end, { type = "oneshot", timeout = 100 })
    end
  end

  if not options.aero_snap then
    return
  end

  runtime.rebind_fn("SUPER + LEFT", "Snap window left (or focus left)", function() M.key_snap("left") end, 'key_snap("left")')
  runtime.rebind_fn("SUPER + RIGHT", "Snap window right (or focus right)", function() M.key_snap("right") end, 'key_snap("right")')
  runtime.rebind_fn("SUPER + UP", "Maximize / snap window up (or focus up)", function() M.key_snap("up") end, 'key_snap("up")')
  runtime.rebind_fn("SUPER + DOWN", "Restore / snap window down (or focus down)", function() M.key_snap("down") end, 'key_snap("down")')
  runtime.rebind_fn("SUPER + SHIFT + LEFT", "Move window to left monitor (or swap left)", function() M.key_move_to_monitor("l") end, 'key_move_to_monitor("l")')
  runtime.rebind_fn("SUPER + SHIFT + RIGHT", "Move window to right monitor (or swap right)", function() M.key_move_to_monitor("r") end, 'key_move_to_monitor("r")')
end

return M
