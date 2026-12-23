-- MyOS: Hyprland configuration (Hyprland 0.57+, Lua).
-- Hyprland 0.57 removed hyprland.conf, so this is the only format it reads.
--
-- Put your own changes in ~/.config/hypr/user.lua. It is loaded last, so it
-- overrides everything here, and MyOS updates never touch it.

local tier = require("modules.tier")

require("modules.environment")
require("modules.look")(tier)
require("modules.animations")(tier)
require("modules.input")
require("modules.rules")(tier)
require("modules.windows")
require("modules.keybinds")
require("modules.autostart")

-- A broken user.lua must not take the desktop down with it.
local path = os.getenv("HOME") .. "/.config/hypr/user.lua"
local file = io.open(path)
if file then
    file:close()
    local ok, err = pcall(dofile, path)
    if not ok then
        hl.notification.create({ text = "user.lua: " .. tostring(err), timeout = 15000, icon = "error" })
    end
end
