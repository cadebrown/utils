local hooks, sent = {}, {}
omniwm = {
   on = function(event, fn) hooks[event] = fn end,
   command = function(_, fn) hooks.reapply = fn end,
   dispatch = function(group, action, target, direction, opts)
     assert(group == "workspace" and action == "move-to-monitor" and opts.force)
     sent[target.id] = direction
   end,
}
dofile("desktop/macos/fold.luau")
local function screen(id, x, y, main)
    return { id = id, main = main, frame = { x=x, y=y, width=100, height=100 } }
end
local main, second, third = screen("a", 0, 0, true), screen("b", -100,0), screen("c",100,0)
local ctx = { monitors = {main}, workspaces = {} }
for i=1,9 do
    ctx.workspaces[i] = {name=tostring(i),id=i,monitor="a"}
end
hooks["config.reloaded"](ctx)
assert(next(sent) == nil)
ctx.monitors = {second, main}
-- Native monitor assignments resolve before the script reads a snapshot.
for i=4,6 do ctx.workspaces[i].monitor="b" end
hooks["monitor.added"](ctx)
for i=1,9 do assert(sent[i] == (i > 6 and "left" or nil)); if i>3 then ctx.workspaces[i].monitor="b" end end
sent = {}
hooks.reapply(ctx)
assert(next(sent) == nil)
ctx.monitors = {second, main, third}
hooks["monitor.added"](ctx)
for i=1,9 do assert(sent[i] == (i > 6 and "right" or nil)) end
ctx.id, ctx.previousMonitorId, ctx.monitorId = 7,"b","a"
ctx.workspaces[7].monitor="a"
sent = {}
hooks["workspace.move_to_monitor"](ctx)
assert(sent[7] == "right")
sent = {}
ctx.monitors = {main,screen("b",0,100)}
hooks["monitor.removed"](ctx)
assert(sent[7] == "up" and sent[1] == nil)

-- Custom ranking puts the menu-bar display second. Workspaces 1 and 4
-- identify the effective roles without relying on positional order.
ctx.monitors = {second, main, third}
for i=1,9 do ctx.workspaces[i].monitor=i<=3 and "c" or "a" end
sent = {}
hooks.reapply(ctx)
for i=1,9 do assert(sent[i] == (i > 6 and "left" or nil)) end
for count=1,2 do
    local file = assert(io.open("desktop/macos/fold.luau"))
    local source = file:read("*a")
    file:close()
    local custom = source:gsub("local capacity = 3","local capacity = "..count)
    assert((loadstring or load)(custom))()
    sent = {}
    hooks.reapply(ctx)
    assert(next(sent) == nil)
end
