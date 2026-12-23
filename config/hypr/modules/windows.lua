-- Minimise. Hyprland has no such state, so minimised windows are parked on a
-- special workspace and brought back when the dock or an app activates them.
local PARK = "special:minimized"

local function parked(w)
    return w ~= nil and w.workspace ~= nil and w.workspace.name == PARK
end

local function restore(w)
    local ws = hl.get_active_workspace()
    if ws then
        hl.dispatch(hl.dsp.window.move({ window = w, workspace = ws.id, follow = true }))
    end
end

local function minimize(w)
    if w and not parked(w) then
        hl.dispatch(hl.dsp.window.move({ window = w, workspace = PARK, follow = false }))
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

return { minimize = minimize }
