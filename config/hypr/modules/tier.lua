-- Graphics tiers. `myos-tier` detects the GPU and writes one word to
-- ~/.local/state/myos/tier; this module turns that word into settings.
--
--   ultra     dedicated GPU           liquid glass, motion blur, wobble
--   balanced  modern integrated GPU   frosted glass, wobble
--   lite      old integrated GPU      one cheap blur pass, no wobble
--   potato    no usable GPU           no blur or shadows, short fades only

local tiers = {
    ultra = {
        blur    = { enabled = true, variant = "acrylic", size = 6, passes = 3, popups = true, xray = false },
        shadow  = { enabled = true, range = 45 },
        wobble  = true,
        motion_blur = true,
        opacity = { active = 0.94, inactive = 0.86 },
        springs = true,
    },
    balanced = {
        blur    = { enabled = true, variant = "kawase", size = 7, passes = 2, popups = true, xray = false },
        shadow  = { enabled = true, range = 30 },
        wobble  = true,
        motion_blur = false,
        opacity = { active = 0.95, inactive = 0.88 },
        springs = true,
    },
    lite = {
        -- xray blurs the wallpaper once and reuses it, instead of re-blurring
        -- whatever is behind each window on every frame.
        blur    = { enabled = true, variant = "kawase", size = 5, passes = 1, popups = false, xray = true },
        shadow  = { enabled = true, range = 14 },
        wobble  = false,
        motion_blur = false,
        opacity = { active = 0.97, inactive = 0.93 },
        springs = true,
    },
    potato = {
        blur    = { enabled = false, variant = "kawase", size = 1, passes = 1, popups = false, xray = true },
        shadow  = { enabled = false, range = 0 },
        wobble  = false,
        motion_blur = false,
        opacity = { active = 1.0, inactive = 1.0 },
        springs = false,
    },
}

local function read_word(path)
    local file = io.open(path)
    if not file then return nil end
    local word = file:read("*l")
    file:close()
    return word and word:match("%a+")
end

local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local name = os.getenv("MYOS_TIER") or read_word(state .. "/myos/tier")
if not tiers[name] then name = "balanced" end

local tier = tiers[name]
tier.name = name
return tier
