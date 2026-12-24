-- Rounded corners, glass, shadows.
return function(tier)
    hl.config({
        general = {
            layout           = "dwindle",
            gaps_in          = 6,
            gaps_out         = { top = 8, right = 12, bottom = 12, left = 12 },
            border_size      = 1,
            resize_on_border = true,
            extend_border_grab_area = 12,
            col = {
                -- A hairline highlight on the edge, like light catching glass.
                active_border   = { colors = { "rgba(ffffff48)", "rgba(ffffff12)" }, angle = 90 },
                inactive_border = "rgba(ffffff14)",
            },
            snap = { enabled = true },
        },

        decoration = {
            rounding         = 14,
            rounding_power   = 2.6, -- 2 is a circle, 4 a squircle: macOS sits in between
            active_opacity   = tier.opacity.active,
            inactive_opacity = tier.opacity.inactive,
            fullscreen_opacity = 1.0,
            dim_special      = 0.35,

            shadow = {
                enabled        = tier.shadow.enabled,
                range          = tier.shadow.range,
                render_power   = 3,
                offset         = { 0, 10 },
                scale          = 0.98,
                color          = "rgba(00000090)",
                color_inactive = "rgba(00000050)",
            },

            blur = {
                enabled           = tier.blur.enabled,
                variant           = tier.blur.variant,
                size              = tier.blur.size,
                passes            = tier.blur.passes,
                xray              = tier.blur.xray,
                popups            = tier.blur.popups,
                popups_ignorealpha = 0.3,
                new_optimizations = true,
                ignore_opacity    = true,
                vibrancy          = 0.35, -- saturated colour bleeding through, as on macOS
                vibrancy_darkness = 0.2,
                brightness        = 0.85,
                contrast          = 1.0,
                noise             = 0.012,
                -- Only read by the "acrylic" variant (ultra tier).
                acrylic = {
                    clarity    = 0.25,
                    refraction = 18.0,
                    bulb       = 36.0,
                    aberration = 0.02,
                    tint       = "rgba(0c0e1622)",
                },
            },

            wobble = {
                enabled   = tier.wobble,
                stiffness = 260,
                damping   = 18,
                intensity = 0.14,
            },
            motion_blur = { enabled = tier.motion_blur, samples = 7 },
        },

        dwindle = { preserve_split = true },

        misc = {
            disable_hyprland_logo    = true,
            disable_splash_rendering = true,
            force_default_wallpaper  = 0,
            background_color         = "rgba(0a0b10ff)",
            animate_manual_resizes   = tier.springs,
            focus_on_activate        = true,
            vrr                      = 2,
            -- Lets myos-lock start a crashed lock screen again.
            allow_session_lock_restore = true,
        },

        -- Often recommended for weak GPUs, but in 0.57.2 it can freeze the screen when
        -- frames run late over a live wallpaper.
        render = { new_render_scheduling = false },

        ecosystem = { no_update_news = true, no_donation_nag = true },
    })
end
