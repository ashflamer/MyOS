-- Motion. Springs are defined by physics, not by a duration: more stiffness is
-- faster, more damping is less bounce. The ratio damping / (2 * sqrt(stiffness))
-- decides the feel: 1.0 settles with no overshoot, 0.7 has a small lively bounce.
return function(tier)
    hl.config({ animations = { enabled = true } })

    hl.curve("ease_out", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
    hl.curve("ease_in",  { type = "bezier", points = { { 0.55, 0.0 }, { 0.80, 0.4 } } })
    hl.curve("linear",   { type = "bezier", points = { { 0.0, 0.0 }, { 1.0, 1.0 } } })

    if not tier.springs then
        -- Software rendering: every animated frame repaints on the CPU, so keep
        -- them few. Windows and workspaces fade for a moment, nothing slides.
        hl.animation({ leaf = "global",     enabled = true, speed = 1.5, bezier = "ease_out" })
        hl.animation({ leaf = "windows",    enabled = true, speed = 1.5, bezier = "ease_out", style = "popin 96%" })
        hl.animation({ leaf = "workspaces", enabled = true, speed = 1.5, bezier = "ease_out", style = "fade" })
        hl.animation({ leaf = "layers",     enabled = true, speed = 1.5, bezier = "ease_out", style = "fade" })
        hl.animation({ leaf = "border",     enabled = false })
        return
    end

    hl.curve("pop",    { type = "spring", mass = 1, stiffness = 300, damping = 25 }) -- ratio 0.72
    hl.curve("glide",  { type = "spring", mass = 1, stiffness = 210, damping = 25 }) -- ratio 0.86
    hl.curve("spaces", { type = "spring", mass = 1, stiffness = 150, damping = 24 }) -- ratio 0.98

    hl.animation({ leaf = "global",      enabled = true, speed = 5, bezier = "ease_out" })

    -- Windows: grow in with a bounce, shrink and fade out, glide when moved.
    hl.animation({ leaf = "windowsIn",   enabled = true, speed = 5,   spring = "pop",     style = "popin 82%" })
    hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.2, bezier = "ease_in", style = "popin 78%" })
    hl.animation({ leaf = "windowsMove", enabled = true, speed = 5,   spring = "glide" })
    hl.animation({ leaf = "fadeIn",      enabled = true, speed = 2.2, bezier = "ease_out" })
    hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.0, bezier = "ease_in" })
    hl.animation({ leaf = "fadeSwitch",  enabled = true, speed = 3,   bezier = "ease_out" })
    hl.animation({ leaf = "fadeShadow",  enabled = true, speed = 3,   bezier = "ease_out" })
    hl.animation({ leaf = "border",      enabled = true, speed = 4,   bezier = "ease_out" })

    -- Workspaces slide sideways like macOS Spaces.
    hl.animation({ leaf = "workspaces",  enabled = true, speed = 5,   spring = "spaces",  style = "slide" })

    -- Minimised windows live on a special workspace. Sliding it vertically makes
    -- them drop towards the dock, the closest Hyprland gets to the genie.
    hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, spring = "glide", style = "slidefadevert 40%" })

    -- Spotlight, notifications, menus.
    hl.animation({ leaf = "layersIn",    enabled = true, speed = 4,   spring = "pop",     style = "popin 92%" })
    hl.animation({ leaf = "layersOut",   enabled = true, speed = 1.8, bezier = "ease_in", style = "popin 95%" })
    hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.8, bezier = "ease_out" })
    hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.6, bezier = "ease_in" })
end
