-- Pure in-process Windows-style Show Desktop toggle (Super+D).
-- Minimizes all non-pinned windows on the active workspace, or restores them
-- without animation and strips transient minimize tags cleanly.

local M = {}

local function has_tag(window, target)
  for _, tag in ipairs(window.tags or {}) do
    if tag == target then
      return true
    end
  end
  return false
end

function M.strip_transient_tags(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag:match("^omarchy%-minimized%-from%-%d+$")
      or tag:match("^omarchy%-showdesktop%-%d+$")
      or tag:match("^omarchy%-minimize%-others%-%d+$") then
      hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = window }))
    end
  end
end

function M.restore_windows(windows, target_ws)
  local ws_str = target_ws ~= nil and tostring(target_ws) or ""
  if not windows or #windows == 0 or ws_str == "" then
    return
  end

  local addrs = {}
  for _, w in ipairs(windows) do
    hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = w }))
    M.strip_transient_tags(w)
    hl.dispatch(hl.dsp.window.move({ workspace = ws_str, window = w }))
    if type(w.address) == "string" and w.address ~= "" then
      addrs[#addrs + 1] = w.address
    end
  end

  if #addrs == 0 then
    return
  end

  if hl and type(hl.timer) == "function" then
    hl.timer(function()
      for _, addr in ipairs(addrs) do
        pcall(hl.dispatch, hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = "address:" .. addr }))
      end
    end, { type = "oneshot", timeout = 400 })
  end
end

function M.toggle()
  local ws = hl.get_active_workspace()
  if not ws or not ws.id or ws.id < 1 then
    return
  end

  local ws_str = tostring(ws.id)
  local show_tag = "omarchy-showdesktop-" .. ws_str
  local min_tag = "omarchy-minimized-from-" .. ws_str

  local open_windows = {}
  for _, w in ipairs(hl.get_workspace_windows(ws_str)) do
    if (w.mapped ~= false) and not w.pinned then
      table.insert(open_windows, w)
    end
  end

  if #open_windows > 0 then
    for _, w in ipairs(open_windows) do
      M.strip_transient_tags(w)
      hl.dispatch(hl.dsp.window.tag({ tag = "+" .. min_tag, window = w }))
      hl.dispatch(hl.dsp.window.tag({ tag = "+" .. show_tag, window = w }))
      hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = w }))
    end
    hl.dispatch(hl.dsp.focus({ workspace = ws_str }))
    return
  end

  local minimized = hl.get_workspace_windows("special:minimized")
  local to_restore = {}
  for _, w in ipairs(minimized) do
    if has_tag(w, show_tag) then
      table.insert(to_restore, w)
    end
  end
  if #to_restore == 0 then
    for _, w in ipairs(minimized) do
      if has_tag(w, min_tag) then
        table.insert(to_restore, w)
      end
    end
  end

  if #to_restore == 0 then
    return
  end

  M.restore_windows(to_restore, ws_str)
end

function M.toggle_minimize_others()
  local active = hl.get_active_window()
  if not active or not active.floating then
    return false
  end

  local ws = (active.workspace and active.workspace.id and active.workspace) or hl.get_active_workspace()
  local ws_id = ws and tonumber(ws.id) or -1
  if ws_id < 1 then
    return false
  end

  local ws_str = tostring(ws_id)
  local min_tag = "omarchy-minimized-from-" .. ws_str
  local others_tag = "omarchy-minimize-others-" .. ws_str

  local others = {}
  for _, w in ipairs(hl.get_workspace_windows(ws_str)) do
    if w.address ~= active.address and (w.mapped ~= false) and not w.pinned then
      table.insert(others, w)
    end
  end

  if #others > 0 then
    for _, w in ipairs(others) do
      M.strip_transient_tags(w)
      hl.dispatch(hl.dsp.window.tag({ tag = "+" .. min_tag, window = w }))
      hl.dispatch(hl.dsp.window.tag({ tag = "+" .. others_tag, window = w }))
      hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = w }))
    end
    hl.dispatch(hl.dsp.focus({ window = active }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = active }))
    return true
  end

  local to_restore = {}
  for _, w in ipairs(hl.get_workspace_windows("special:minimized")) do
    if has_tag(w, others_tag) then
      table.insert(to_restore, w)
    end
  end

  if #to_restore == 0 then
    return false
  end

  M.restore_windows(to_restore, ws_str)
  hl.dispatch(hl.dsp.focus({ window = active }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = active }))
  return true
end

function M.minimize_window(w)
  w = w or (hl.get_active_window and hl.get_active_window())
  if not w or not w.address then
    return false
  end
  local ws_id = tonumber(w.workspace and w.workspace.id)
  if not ws_id or ws_id < 1 then
    return false
  end
  local ws_str = tostring(ws_id)
  M.strip_transient_tags(w)
  hl.dispatch(hl.dsp.window.tag({ tag = "+omarchy-minimized-from-" .. ws_str, window = w }))
  hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = w }))
  hl.dispatch(hl.dsp.focus({ workspace = ws_str }))
  return true
end

return M
