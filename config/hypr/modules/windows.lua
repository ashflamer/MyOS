-- Minimise. Hyprland has no such state, so minimised windows are parked on a
-- special workspace and brought back when the dock or an app activates them.
local PARK = "special:minimized"

local function parked(w)
    return w ~= nil and w.workspace ~= nil and w.workspace.name == PARK
end

local parked_stack = {}

local function unpark(w)
    for i = #parked_stack, 1, -1 do
        if parked_stack[i] == w then table.remove(parked_stack, i) end
    end
end

local function restore(w)
    local ws = hl.get_active_workspace()
    if ws then
        unpark(w)
        hl.dispatch(hl.dsp.window.move({ window = w, workspace = ws.id, follow = true }))
    end
end

local function minimize(w)
    if w and not parked(w) then
        parked_stack[#parked_stack + 1] = w
        hl.dispatch(hl.dsp.window.move({ window = w, workspace = PARK, follow = false }))
    end
end

-- Super+M toggles: minimise the focused window, or bring back the last
-- window that was minimised when the desktop itself has focus.
local function toggle()
    local w = hl.get_active_window()
    if w and not parked(w) then minimize(w); return end
    while #parked_stack > 0 do
        local last = parked_stack[#parked_stack]
        if parked(last) then restore(last); return end
        table.remove(parked_stack)
    end
end

-- Minimise buttons and the dock ask through this event.
hl.on("window.minimize", function(w, wanted)
    if wanted then minimize(w) elseif parked(w) then restore(w) end
end)

-- Activating a parked window (dock click, switcher, notification) restores it.
hl.on("window.active", function(w)
    if parked(w) then restore(w) end
end)

return { minimize = minimize, toggle = toggle }
