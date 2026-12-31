-- Load explicitly from Hammerspoon's init.lua. No bindings are installed until start().
local M = {}
local function hasFlag(bits, flag) return math.floor(bits / flag) % 2 == 1 end

local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
local function clamp(x) return math.max(0, math.min(1, x)) end
function M.transferPoint(p, a, b)
  if a.w <= 0 or a.h <= 0 or b.w <= 0 or b.h <= 0 then return nil end
  return {x = b.x + clamp((p.x-a.x)/a.w)*math.max(0,b.w-1),
          y = b.y + clamp((p.y-a.y)/a.h)*math.max(0,b.h-1)}
end

-- A complete snapshot is required; OmniWM returns displays in cyclic order.
function M.columnTarget(state, previous)
  if not state or not state.displays or not state.window or not state.workspaces then return nil end
  local w, ds = state.window, state.displays
  if not w.id or not w.workspace or not w.display or #ds < 2 then return nil end
  local index
  for i, d in ipairs(ds) do if d.id == w.display.id and d.isCurrent then index = i end end
  if not index or not ds[index].activeWorkspace or ds[index].activeWorkspace.id ~= w.workspace.id then return nil end
  local dest = ds[((index - 1 + (previous and -1 or 1)) % #ds) + 1]
  local target = dest and dest.activeWorkspace
  if not target or type(target.number) ~= 'number' or target.number < 1 or target.number % 1 ~= 0
     or target.rawName ~= tostring(target.number) or target.id == w.workspace.id then return nil end
  local sourceLayout, targetLayout
  for _, ws in ipairs(state.workspaces) do
    if ws.id == w.workspace.id then sourceLayout = ws.layout end
    if ws.id == target.id then targetLayout = ws.layout end
  end
  if sourceLayout ~= 'niri' or targetLayout ~= 'niri' then return nil end
  return {window = w.id, source = w.workspace.id, display = w.display.id,
          target = target.id, targetDisplay = dest.id, number = target.number}
end

function M.start(options)
  options = options or {}
  assert(not M.tap, 'automation is already started')
  local ctl = options.omniwmctl or 'omniwmctl'
  local scriptDir = assert(options.scriptDir, 'scriptDir is required')
  local function warn(message) hs.alert.show('Workstation: ' .. message) end
  local function ipc(args)
    local out, ok = hs.execute(quote(ctl) .. ' --json ' .. args, false)
    if not ok then return nil end
    local decoded, parsed = pcall(hs.json.decode, out)
    if not decoded or not parsed or not parsed.ok or parsed.status == 'ignored' then return nil end
    return parsed
  end
  local function focused()
    local response = ipc('query focused-monitor')
    return response and response.result and response.result.payload
  end
  local function screen(id)
    for _, s in ipairs(hs.screen.allScreens()) do
      if id == 'display:' .. tostring(s:id()) then return s end
    end
  end
  local function focus(previous)
    local before = focused()
    local source = before and before.display and screen(before.display.id)
    if not source then return warn('Cannot identify the focused display') end
    local point = hs.mouse.absolutePosition()
    if not ipc('command focus-monitor ' .. (previous and 'prev' or 'next')) then
      return warn('OmniWM did not focus a display')
    end
    local after = focused()
    local destination = after and after.display and screen(after.display.id)
    if not destination or after.display.id == before.display.id then
      return warn('Display focus could not be verified')
    end
    local target = M.transferPoint(point, source:fullFrame(), destination:fullFrame())
    if target then hs.mouse.absolutePosition(target) else warn('Invalid display geometry') end
  end
  local function payload(args)
    local r = ipc(args)
    return r and r.result and r.result.payload
  end
  local function snapshot(previous)
    local d, w, ws = payload('query displays'), payload('query focused-window'), payload('query workspaces')
    return M.columnTarget({displays = d and d.displays, window = w and w.window,
                           workspaces = ws and ws.workspaces}, previous)
  end
  local function moveColumn(previous)
    local a, b = snapshot(previous), snapshot(previous)
    if not a or not b then return warn('Cannot identify a Niri column and destination workspace') end
    for _, key in ipairs({'window','source','display','target','targetDisplay','number'}) do
      if a[key] ~= b[key] then return warn('Focus or destination changed; column not moved') end
    end
    local response = ipc('command move-column-to-workspace ' .. tostring(b.number))
    if not response or response.status ~= 'executed' then return warn('OmniWM did not confirm the column command') end
    local windows = payload('query windows --window ' .. quote(b.window))
    local moved = windows and windows.windows and windows.windows[1]
    if not moved or not moved.workspace or moved.workspace.id ~= b.target then
      warn('Column command ran, but destination could not be verified; inspect OmniWM')
    end
  end
  local function launch(name)
    local task = hs.task.new(scriptDir .. '/workstation-new-' .. name, function(code, _, err)
      if code ~= 0 then warn(name .. ' failed: ' .. (err or '')) end
    end)
    if not task or not task:start() then warn('Cannot start ' .. name) end
  end
  local keys = hs.keycodes.map
  -- macOS may already own the screenshot chords. hs.hotkey.bind can then
  -- return nil, leaving Apple's save-only action in charge. Route a plain
  -- Cmd+Shift chord through our existing event tap instead. Never swallow
  -- Control variants, which are the system's explicit clipboard shortcuts.
  local captures = {
    [keys['3'] or 20] = options.allDisplays == true and {'--all-displays', 'display'} or {'display'},
    [keys['4'] or 21] = {'selection'},
    [keys['5'] or 23] = {'record'},
  }
  local function capture(args)
    if M.captureTask then return warn('A capture is already in progress') end
    local task
    local function finished(code)
      if M.captureTask == task then M.captureTask = nil end
      -- Do not include child stderr, file paths, or captured data in alerts.
      if code == 2 then
        warn('Screenshot saved. A newer clipboard item was left in place')
      elseif code == 3 then
        warn('Screenshot saved, but clipboard copy failed. Copy the saved file manually')
      elseif code == 4 then
        warn('Cannot save capture. Check the configured folder and free space')
      elseif code ~= 0 then
        warn('Capture failed. Check Hammerspoon Screen Recording permission and reopen the app')
      end
    end
    local ok, started = pcall(function()
      task = hs.task.new(options.captureCommand, finished, args)
      M.captureTask = task
      return task and task:start()
    end)
    if not ok or not started then
      M.captureTask = nil
      warn('Cannot start capture. Review the capture command and reload Hammerspoon')
    end
  end
  M.tap = hs.eventtap.new({hs.eventtap.event.types.keyDown}, function(event)
    local raw = event:rawFlags()
    local flags = event:getFlags()
    local key = event:getKeyCode()
    if options.captureCommand and flags.cmd and flags.shift and not flags.ctrl and
       not flags.alt and not flags.fn and captures[key] then
      local repeating = event:getProperty(hs.eventtap.event.properties.keyboardEventAutorepeat) == 1
      -- If the grant is missing, let macOS receive the original shortcut.
      -- Never open a permission prompt or perform a capture inside this tap.
      local ok, allowed = pcall(hs.screenRecordingState, false)
      if not ok or not allowed then
        if not repeating then
          hs.timer.doAfter(0, function()
            warn('Using macOS capture. Enable Screen Recording for Hammerspoon and reopen it to save and copy')
          end)
        end
        return false
      end
      if not repeating then
        local tap = M.tap
        hs.timer.doAfter(0, function()
          if tap == M.tap then capture(captures[key]) end
        end)
      end
      return true
    end
    -- NX_DEVICERALTKEYMASK and NX_DEVICELALTKEYMASK distinguish the two Options.
    if not hasFlag(raw, 0x40) or hasFlag(raw, 0x20) or flags.cmd or flags.ctrl then return false end
    local page = key == keys.pageup or key == keys.pagedown
    if flags.fn and not page then return false end
    if event:getProperty(hs.eventtap.event.properties.keyboardEventAutorepeat) == 1 then
      return page or (not flags.shift and (key == keys["return"] or key == keys.b or
        (options.clipboardCommand ~= nil and key == keys.p)))
    end
    if options.clipboardCommand and not flags.shift and key == keys.p then
      local task = hs.task.new(options.clipboardCommand, function(code)
        if code ~= 0 then warn("Clipboard history is not available") end
      end, {"toggle"})
      if not task or not task:start() then warn("Cannot open clipboard history") end
      return true
    end
    if not flags.shift and key == keys["return"] then launch('rex'); return true end
    if not flags.shift and key == keys.b then launch('chrome'); return true end
    if page then
      -- Keep blocking IPC outside the macOS event tap. Abort overlapping moves.
      if M.busy then return true end
      M.busy = true
      hs.timer.doAfter(0, function()
        local ok, message = pcall(flags.shift and moveColumn or focus, key == keys.pageup)
        M.busy = false
        if not ok then warn(tostring(message)) end
      end)
      return true
    end
    return false
  end):start()
  if not M.tap or not M.tap:isEnabled() then
    warn('Shortcuts unavailable. Check Hammerspoon Accessibility permission and reload')
  end
  if options.guardShortcuts ~= false then
    M.guard = hs.timer.doEvery(5, function()
      if not M.tap or M.tap:isEnabled() or hs.eventtap.isSecureInputEnabled() then return end
      if hs.accessibilityState(false) then M.tap:start() end
    end)
  end
  return M
end
function M.stop()
  if M.guard then M.guard:stop(); M.guard = nil end
  if M.tap then M.tap:stop(); M.tap = nil end
end
return M
