return function(tier)
    local blur = tier.blur.enabled

    -- Shell surfaces. ignore_alpha keeps the blur inside the rounded shape:
    -- anything more transparent than the threshold is left untouched.
    -- Patterns must match the whole name.
    local glass = {
        { "^waybar$",             0.15 },
        { "^rofi$",               0.15 },
        { "^swaync-.*$",           0.15 },
        { "^myos-dock$",          0.10 },
        { "^myos-clock$",         0.05 },
        { "^myos-switcher$",      0.10 },
    }
    for _, rule in ipairs(glass) do
        hl.layer_rule({ match = { namespace = rule[1] }, blur = blur, ignore_alpha = rule[2] })
    end
    hl.layer_rule({ match = { namespace = "^waybar$" }, blur_popups = blur })
    hl.layer_rule({ match = { namespace = "^rofi$" }, dim_around = true })
    hl.layer_rule({ match = { namespace = "^swaync-.*$" }, animation = "slide right" })
    -- The dock and the switcher animate themselves; the selection box must not.
    hl.layer_rule({ match = { namespace = "^(myos-dock|myos-switcher|myos-clock|selection|hyprpicker)$" }, no_anim = true })

    -- Media and pixels should never be see-through.
    hl.window_rule({
        name  = "opaque-media",
        match = { class = "^(mpv|org.gnome.Loupe|firefox|chromium|google-chrome|brave-browser|vlc|gimp|krita|steam_app_.*|gamescope|wine|.*\\.exe)$" },
        opacity = "1.0 override 1.0 override",
    })

    -- Small tools float in the middle, as dialogs do on macOS.
    hl.window_rule({
        name  = "float-tools",
        match = { class = "^(org.pulseaudio.pavucontrol|pavucontrol|blueman-manager|nm-connection-editor|nwg-look|qt6ct|kvantummanager|file-roller|org.gnome.FileRoller|myos-float|xdg-desktop-portal-gtk|system-config-printer)$" },
        float = true, center = true, size = { "monitor_w * 0.5", "monitor_h * 0.6" },
    })
    hl.window_rule({ name = "password-prompt", match = { class = "^polkit-mate.*$" }, float = true, center = true, dim_around = true })
    hl.window_rule({ name = "float-modals", match = { modal = true }, float = true, center = true })

    hl.window_rule({
        name  = "picture-in-picture",
        match = { title = "^(Picture.in.[Pp]icture)$" },
        float = true, pin = true, keep_aspect_ratio = true, opacity = "1.0 override 1.0 override",
        size  = { "monitor_w * 0.25", "monitor_h * 0.25" },
        move  = { "monitor_w * 0.73", "monitor_h * 0.07" },
    })

    -- Tiled windows need no drop shadow. Skipping it saves a full-size draw each.
    hl.window_rule({ name = "tiled-no-shadow", match = { float = false }, no_shadow = true })

    hl.window_rule({ name = "no-idle-fullscreen", match = { class = ".*" }, idle_inhibit = "fullscreen" })

    -- XWayland drag-and-drop ghosts must not steal focus.
    hl.window_rule({
        name  = "fix-xwayland-drags",
        match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
        no_focus = true,
    })
end
