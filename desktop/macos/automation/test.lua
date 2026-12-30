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
local callback, starts, launches, bindings = nil, 0, {}, {}
hs={ timer={doAfter=function(_,fn) fn() end}, keycodes={map={['return']=36,b=11,pageup=116,pagedown=121}},
 eventtap={event={types={keyDown=10},properties={keyboardEventAutorepeat=8}}, new=function(_,fn) callback=fn; return {start=function(self) starts=starts+1; return self end,stop=function() end} end},
 task={new=function(path,done,args) launches[#launches+1]={path,args}; return {start=function() return true end} end},
 alert={show=function() end}, hotkey={bind=function(mod,key,fn) bindings[key]=fn; return {delete=function() end} end} }
module.start({scriptDir='/tmp/bin',captureCommand='/tmp/capture'})
local function event(raw,flags,key) return {getProperty=function() return 0 end,rawFlags=function() return raw end,getFlags=function() return flags end,getKeyCode=function() return key end} end
assert(callback(event(0x40,{},36))); eq(launches[1][1],'/tmp/bin/workstation-new-rex')
assert(not callback(event(0x20,{},36))); assert(not callback(event(0x60,{},36)))
assert(not callback(event(0x40,{cmd=true},36))); assert(callback(event(0x40,{},11)))
eq(launches[2][1],'/tmp/bin/workstation-new-chrome')
bindings['4'](); eq(launches[3][1],'/tmp/capture'); eq(launches[3][2][1],'selection')
bindings.f12()
eq(launches[4][1],"/usr/bin/osascript")
assert(launches[4][2][2]:find("client.quick_terminal.toggle",1,true))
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
assert(callback(event(0x40,{shift=true},121)))
eq(#calls,8); eq(#alerts,0)
calls={}; changed=true; windowReads=0
assert(callback(event(0x40,{shift=true},121)))
eq(#calls,6); assert(#alerts==1)
module.stop(); print('automation synthetic checks passed')
