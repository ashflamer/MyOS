hl.config({
    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        repeat_rate  = 40,
        repeat_delay = 280,
        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            clickfinger_behavior = true, -- two-finger click is right click
            scroll_factor        = 0.5,
        },
    },
    gestures = {
        workspace_swipe_distance  = 260,
        workspace_swipe_create_new = true,
    },
})

-- macOS trackpad gestures.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up",    action = function() hl.dispatch(hl.dsp.global("myos:switcher-toggle")) end })
hl.gesture({ fingers = 4, direction = "pinchin", action = function() hl.exec_cmd("myos-menu launchpad") end })
