-- Optional right-Option launch keys. Change the application names to suit.
-- Hammerspoon needs Accessibility and Input Monitoring permissions.
local actions = {
  [hs.keycodes.map["return"]] = function() hs.application.launchOrFocus("Terminal") end,
  [hs.keycodes.map.b] = function() hs.application.launchOrFocus("Safari") end,
}
local event = hs.eventtap.event
local rightOptionMask = 0x40
launchTap = hs.eventtap.new({event.types.keyDown}, function(key)
  local modifiers = key:getFlags()
  if modifiers.cmd or modifiers.ctrl or modifiers.shift then return false end
  local action = actions[key:getKeyCode()]
  if not action or (key:getRawEventData().CGEventData.flags & rightOptionMask) == 0 then
    return false
  end
  if key:getProperty(event.properties.keyboardEventAutorepeat) == 0 then
    hs.timer.doAfter(0, action)
  end
  return true
end):start()
