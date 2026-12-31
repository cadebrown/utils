local module = dofile('desktop/macos/automation/automation.lua')
local function eq(a,b) assert(a == b, tostring(a) .. ' ~= ' .. tostring(b)) end
local p = module.transferPoint({x=500,y=250}, {x=0,y=0,w=1000,h=500}, {x=1000,y=0,w=2000,h=1000})
eq(p.x, 1999.5); eq(p.y, 499.5)
assert(not module.transferPoint({x=0,y=0}, {x=0,y=0,w=0,h=1}, {x=0,y=0,w=1,h=1}))
local function state()
 return {window={id='win',workspace={id='one'},display={id='display:1'}},
 displays={{id='display:1',isCurrent=true,activeWorkspace={id='one'}},
           {id='display:2',activeWorkspace={id='two',number=2,rawName='2'}}},
 workspaces={{id='one',layout='niri'},{id='two',layout='niri'}}}
end
local s=state(); local target=module.columnTarget(s,false)
eq(target.window,'win'); eq(target.number,2); eq(module.columnTarget(s,true).target,'two')
s.displays[2].activeWorkspace.rawName='named'; assert(not module.columnTarget(s,false))
s=state(); s.workspaces[2].layout='dwindle'; assert(not module.columnTarget(s,false))
s=state(); s.displays[1].isCurrent=false; assert(not module.columnTarget(s,false))
local callback, starts, launches, notices = nil, 0, {}, {}
local enabled, permitted, secure, access, guard = true, true, false, true
local function fakeTimer(seconds,fn)
  eq(seconds,5); guard=fn; return { stop=function() guard=nil end }
end
hs={ timer={doAfter=function(_,fn) fn() end,doEvery=fakeTimer},
 keycodes={map={['return']=36,b=11,pageup=116,pagedown=121,['3']=20,['4']=21,['5']=23}},
 eventtap={event={types={keyDown=10},properties={keyboardEventAutorepeat=8}},
   isSecureInputEnabled=function() return secure end,
   new=function(_,fn) callback=fn; return {
     start=function(self) starts=starts+1; enabled=access; return self end,
     isEnabled=function() return enabled end, stop=function() enabled=false end} end},
 task={new=function(path,done,args) launches[#launches+1]={path,args,done}; return {start=function() return true end} end},
 accessibilityState=function(prompt) assert(not prompt);return access end,
 screenRecordingState=function(prompt) assert(not prompt); return permitted end,
 alert={show=function(msg) notices[#notices+1]=msg end} }
module.start({scriptDir='/tmp/bin',captureCommand='/tmp/capture',allDisplays=true})
local function event(raw,flags,key) return {getProperty=function() return 0 end,rawFlags=function() return raw end,getFlags=function() return flags end,getKeyCode=function() return key end} end
assert(callback(event(0x40,{},36))); eq(launches[1][1],'/tmp/bin/workstation-new-rex')
assert(not callback(event(0x20,{},36))); assert(not callback(event(0x60,{},36)))
assert(not callback(event(0x40,{cmd=true},36))); assert(callback(event(0x40,{},11)))
eq(launches[2][1],'/tmp/bin/workstation-new-chrome')
local function chord(code, extra, repeating)
  local flags={cmd=true, shift=true}
  if extra then flags[extra]=true end
  local e=event(0,flags,code)
  if repeating then e.getProperty=function() return 1 end end
  return callback(e)
end
assert(not chord(20,'ctrl')); assert(not chord(21,'alt')); assert(not chord(23,'fn'))
assert(not callback(event(0,{cmd=true},20))); assert(not callback(event(0,{shift=true},21)))
assert(not callback(event(0,{},111)), "F12 belongs to Rex")
assert(chord(20,nil,true)); eq(#launches,2)
assert(chord(21)); eq(launches[3][1],'/tmp/capture'); eq(launches[3][2][1],'selection')
assert(chord(20)); eq(#launches,3); assert(notices[1]:find('in progress'))
launches[3][3](0)
assert(chord(20));eq(launches[4][2][1],'--all-displays');eq(launches[4][2][2],'display')
launches[4][3](2);assert(notices[2]:find('newer clipboard'))
assert(chord(23));eq(launches[5][2][1],'record')
launches[5][3](3,'','private text');assert(notices[3]:find('copy failed'));assert(not notices[3]:find('private text'))
permitted=false
for _,code in ipairs({20,21,23}) do
  assert(not chord(code)); assert(not chord(code,nil,true))
end
eq(#launches,5);eq(#notices,6);assert(notices[4]:find('Screen'))
local permissionQuery = hs.screenRecordingState
hs.screenRecordingState = function() error('private permission failure') end
assert(not chord(21));eq(#launches,5);assert(not notices[#notices]:find('private'))
hs.screenRecordingState = permissionQuery
guard();eq(starts,1)
enabled=false;secure=true;guard();eq(starts,1)
secure=false;access=false;guard();eq(starts,1)
access=true;guard();eq(starts,2)
module.stop()
assert(not guard and not enabled)
permitted=true
module.start({scriptDir='/tmp/bin',captureCommand='/tmp/capture',guardShortcuts=false,allDisplays=false})
assert(not guard)
local realTask = hs.task.new
hs.task.new = function() return { start=function() error("private exception text") end } end
assert(chord(21));assert(not module.captureTask)
assert(notices[#notices]:find('Cannot start capture'))
assert(not notices[#notices]:find('private exception'))
hs.task.new=realTask
assert(chord(20));eq(#launches[6][2],1);eq(launches[6][2][1],'display')
launches[6][3](0)
module.stop()
-- Older startup files invoke a capture helper without --all-displays support.
module.start({scriptDir='/tmp/bin',captureCommand='/tmp/capture-v1'})
assert(chord(20));eq(#launches[7][2],1);eq(launches[7][2][1],'display')
launches[7][3](0)
module.stop()
-- Exercise the complete IPC route with synthetic responses; no shell or app is run.
local calls, alerts, current, changed = {}, {}, state(), false
hs.alert.show=function(message) alerts[#alerts+1]=message end
hs.execute=function(command)
 calls[#calls+1]=command
 if command:find('query displays',1,true) then return 'displays', true end
 if command:find('query focused-window',1,true) then return 'window', true end
 if command:find('query workspaces',1,true) then return 'workspaces', true end
 if command:find('command move-column-to-workspace 2',1,true) then return 'command', true end
 if command:find('query windows',1,true) then return 'moved', true end
 error('unexpected command '..command)
end
local windowReads=0
hs.json={decode=function(which)
 local payload
 if which=='displays' then payload={displays=current.displays}
 elseif which=='window' then
  windowReads=windowReads+1
  local w=current.window
  if changed and windowReads==2 then w={id='different',workspace=w.workspace,display=w.display} end
  payload={window=w}
 elseif which=='workspaces' then payload={workspaces=current.workspaces}
 elseif which=='moved' then payload={windows={{workspace={id='two'}}}}
 else return {ok=true,status='executed'} end
 return {ok=true,status='success',result={payload=payload}}
end}
module.start({scriptDir='/tmp/bin',omniwmctl='/tmp/omniwmctl'})
assert(not chord(21), "no capture adapter selected")
assert(callback(event(0x40,{shift=true},121)))
eq(#calls,8); eq(#alerts,0)
calls={}; changed=true; windowReads=0
assert(callback(event(0x40,{shift=true},121)))
eq(#calls,6); assert(#alerts==1)
module.stop(); print('automation synthetic checks passed')
