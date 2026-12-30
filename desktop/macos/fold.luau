-- OmniWM knows the three monitor roles. A missing tertiary display would
-- otherwise use geometry or the primary screen instead of the secondary.
local capacity = 3
local reads = { reads = { "monitors", "workspaces", "frames", "details" } }
local pending = {}
local function step(ctx, ws, destination, remaining)
    if remaining < 1 or not ws.monitor or ws.monitor == destination.id then return end
    local source
    for _, screen in ipairs(ctx.monitors) do
        if screen.id == ws.monitor then source = screen end
    end
    if not source or not source.frame or not destination.frame then return end
    local src, dst = source.frame, destination.frame
    local dx = dst.x + dst.width / 2 - src.x - src.width / 2
    local dy = dst.y + dst.height / 2 - src.y - src.height / 2
    if dx == 0 and dy == 0 then return end
    local side = dy > 0 and "up" or "down"
    if math.abs(dx) >= math.abs(dy) then side = dx > 0 and "right" or "left" end
    -- Directional moves can need a second hop when the main display is in
    -- the middle. Never keep cycling after a refused or ambiguous move.
    pending[ws.id] = { from = source.id, to = destination.id, left = remaining - 1 }
    omniwm.dispatch("workspace", "move-to-monitor", { id = ws.id }, side, { force = true })
end
local function arrange(ctx)
    pending = {}
    if not ctx.monitors or not ctx.workspaces or #ctx.monitors < 2 then return end
    if ctx.truncated and (ctx.truncated.monitors or ctx.truncated.workspaces) then return end
    -- Read the actual roles from anchored workspaces. This respects a user
    -- ranking in Settings even when it differs from the menu-bar display.
    local role, displays = {}, {}
    for _, screen in ipairs(ctx.monitors) do displays[screen.id] = screen end
    for _, ws in ipairs(ctx.workspaces) do
        if ws.name == "1" then role[1] = displays[ws.monitor] end
        if ws.name == "4" then role[2] = displays[ws.monitor] end
    end
    if not role[1] or not role[2] or capacity == 1 then return end
    -- The native role assignments own 1–6. Wait for those to settle on hotplug.
    if role[1].id == role[2].id then return end
    local target = role[2]
    if #ctx.monitors >= 3 and capacity == 3 then
        if #ctx.monitors > 3 then return end
        for _, screen in ipairs(ctx.monitors) do
            if screen.id ~= role[1].id and screen.id ~= role[2].id then target = screen end
        end
    end
    for _, ws in ipairs(ctx.workspaces) do
        if ws.name == "7" or ws.name == "8" or ws.name == "9" then
            step(ctx, ws, target, 2)
        end
    end
end
omniwm.on("workspace.move_to_monitor", function(ctx)
    local move = pending[ctx.id]
    if not move then return end
    pending[ctx.id] = nil
    if not ctx.monitors or not ctx.workspaces or ctx.previousMonitorId ~= move.from or move.to == ctx.monitorId then return end
    for _, screen in ipairs(ctx.monitors) do
        if screen.id == move.to then
            for _, ws in ipairs(ctx.workspaces) do
                if ws.id == ctx.id and ws.monitor == ctx.monitorId then step(ctx, ws, screen, move.left) end
            end
        end
    end
end, reads)
for _, event in ipairs({ "config.reloaded", "monitor.added", "monitor.removed", "monitor.layout_changed" }) do
    omniwm.on(event, arrange, reads)
end
omniwm.command("Arrange numbered workspaces", arrange, reads)
