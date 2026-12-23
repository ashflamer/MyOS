-- SUPER (the Windows key) plays the part of Command. `myos-menu keys` shows
-- this list on screen, generated from the descriptions below.
local windows = require("modules.windows")
local mod = "SUPER"

local function bind(keys, action, description, flags)
    flags = flags or {}
    flags.description = description
    return hl.bind(keys, action, flags)
end
local run = hl.dsp.exec_cmd

-- Apps
bind(mod .. " + Space",          run("myos-menu spotlight"),  "Spotlight search")
bind(mod .. " + A",              run("myos-menu launchpad"),  "Launchpad")
bind(mod .. " + Return",         run("kitty"),                "Terminal")
bind(mod .. " + E",              run("thunar"),               "Files")
bind(mod .. " + B",              run("firefox"),              "Browser")
bind(mod .. " + V",              run("myos-menu clipboard"),  "Clipboard history")
bind(mod .. " + N",              run("swaync-client -t -sw"), "Control centre")
bind(mod .. " + W",              run("myos-menu wallpaper"),  "Choose wallpaper")
bind(mod .. " + G",              run("myos-menu tier"),       "Graphics quality")
bind(mod .. " + slash",          run("myos-menu keys"),       "Show shortcuts")
bind(mod .. " + Escape",         run("myos-menu power"),      "Power menu")
bind(mod .. " + L",              run("loginctl lock-session"), "Lock screen")

-- Windows
bind(mod .. " + Q",         hl.dsp.window.close(),                            "Close window")
bind(mod .. " + M",         function() windows.minimize(hl.get_active_window()) end, "Minimise window")
bind(mod .. " + F",         hl.dsp.window.fullscreen({ mode = "fullscreen" }), "Full screen")
bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized" }),  "Zoom window")
bind(mod .. " + T",         hl.dsp.window.float({ action = "toggle" }),        "Float or tile window")
bind(mod .. " + C",         hl.dsp.window.center(),                            "Centre window")
bind(mod .. " + P",         hl.dsp.window.pin(),                               "Keep window on top")
bind(mod .. " + J",         hl.dsp.layout("togglesplit"),                      "Flip split direction")

for key, direction in pairs({ left = "left", right = "right", up = "up", down = "down" }) do
    bind(mod .. " + " .. key,         hl.dsp.focus({ direction = direction }),       "Focus " .. direction)
    bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = direction }), "Move window " .. direction)
end
for key, delta in pairs({ left = { -60, 0 }, right = { 60, 0 }, up = { 0, -60 }, down = { 0, 60 } }) do
    bind(mod .. " + CTRL + " .. key, hl.dsp.window.resize({ x = delta[1], y = delta[2], relative = true }),
        "Resize window " .. key, { repeating = true })
end
bind(mod .. " + mouse:272", hl.dsp.window.drag(),   "Drag window",   { mouse = true })
bind(mod .. " + mouse:273", hl.dsp.window.resize(), "Resize window", { mouse = true })

-- 3D window switcher. It stays open while the modifier is held, like Cmd+Tab.
-- Polling the key is deliberate: a quick tap can release the modifier before the
-- switcher has keyboard focus, and it would then miss the release and stay open.
local watching
local function switcher(modifier, step)
    return function()
        hl.dispatch(hl.dsp.global("myos:switcher-" .. step))
        if watching then return end
        watching = hl.timer(function()
            if hl.is_key_down(modifier .. "_L") or hl.is_key_down(modifier .. "_R") then return end
            watching:set_enabled(false)
            watching = nil
            hl.dispatch(hl.dsp.global("myos:switcher-commit"))
        end, { timeout = 30, type = "repeat" })
    end
end
bind(mod .. " + Tab",         switcher("Super", "next"), "3D window switcher")
bind(mod .. " + SHIFT + Tab", switcher("Super", "prev"), "3D window switcher, backwards")
bind("ALT + Tab",             switcher("Alt", "next"),   "3D window switcher")
bind("ALT + SHIFT + Tab",     switcher("Alt", "prev"),   "3D window switcher, backwards")

-- Workspaces
for i = 1, 10 do
    local key = i % 10
    bind(mod .. " + " .. key,         hl.dsp.focus({ workspace = i }),       "Workspace " .. i)
    bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), "Move window to workspace " .. i)
end
bind(mod .. " + bracketright", hl.dsp.focus({ workspace = "r+1" }), "Next workspace")
bind(mod .. " + bracketleft",  hl.dsp.focus({ workspace = "r-1" }), "Previous workspace")
bind(mod .. " + mouse_down",   hl.dsp.focus({ workspace = "e+1" }), "Next workspace")
bind(mod .. " + mouse_up",     hl.dsp.focus({ workspace = "e-1" }), "Previous workspace")
bind(mod .. " + S",            hl.dsp.workspace.toggle_special("scratch"),               "Scratchpad")
bind(mod .. " + SHIFT + S",    hl.dsp.window.move({ workspace = "special:scratch" }),    "Move window to scratchpad")

-- Screenshots
bind("Print",             run("myos-screenshot area"),   "Screenshot an area")
bind("SHIFT + Print",     run("myos-screenshot screen"), "Screenshot the screen")
bind(mod .. " + Print",   run("myos-screenshot window"), "Screenshot the window")
bind(mod .. " + SHIFT + C", run("hyprpicker -a"),        "Pick a colour")

-- Hardware keys. These also work on the lock screen.
local held, once = { locked = true, repeating = true }, { locked = true }
local function key(name, command, flags)
    hl.bind(name, run(command), flags)
end
key("XF86AudioRaiseVolume",  "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", held)
key("XF86AudioLowerVolume",  "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",      held)
key("XF86AudioMute",         "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",     once)
key("XF86AudioMicMute",      "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",   once)
key("XF86MonBrightnessUp",   "brightnessctl -e4 -n2 set 5%+",                  held)
key("XF86MonBrightnessDown", "brightnessctl -e4 -n2 set 5%-",                  held)
key("XF86AudioPlay",         "playerctl play-pause", once)
key("XF86AudioPause",        "playerctl play-pause", once)
key("XF86AudioNext",         "playerctl next",       once)
key("XF86AudioPrev",         "playerctl previous",   once)
