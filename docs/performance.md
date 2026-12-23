# Performance on weak hardware

## Tiers

`myos-tier auto` looks at your GPU and picks a tier. Change it with `Super+G` or
`myos-tier NAME`; it applies at once.

| | ultra | balanced | lite | potato |
|---|---|---|---|---|
| Meant for | Graphics card | Integrated GPU from about 2016 | Integrated GPU from 2012 to 2015 | No usable GPU |
| Blur | Liquid glass, 3 passes | Frosted, 2 passes | 1 pass, wallpaper only | Off |
| Shadows | Large | Medium | Small | Off |
| Window motion | Springs, wobble, motion blur | Springs, wobble | Springs | Short fades |
| Live wallpaper | Yes | Yes | Yes | Still frame |
| 3D switcher | Live windows, reflections | Window snapshots, reflections | Window snapshots | App icons |

## The light session

Hyprland needs OpenGL ES 3. When the GPU cannot offer that, the **MyOS** entry on the
login screen starts labwc instead, which can draw with the CPU alone. You keep the
bar, dock, Spotlight, themes and shortcuts, but there is no blur and no animation.
Pick **MyOS Light** yourself to save memory on any machine, or **MyOS Hyprland** to
force the full session.

## If it still feels slow

Try these in order. The first ones help most.

1. **Turn blur off.** It costs more than everything else together. In
   `~/.config/hypr/user.lua`:
   ```lua
   hl.config({ decoration = { blur = { enabled = false } } })
   ```
2. **Use a still wallpaper, or a smaller video.** A 4K 60 fps video keeps the decoder
   and the compositor busy all the time, and blur has to be recalculated for each new
   frame. `myos-wallpaper optimize FILE` makes a 1080p 30 fps H.264 copy, which almost
   every GPU since 2012 decodes in hardware. Check that yours does with `vainfo`.
3. **Avoid fractional scaling.** At scale 1.5, apps without support for it draw at
   2 and are then shrunk. Use 1 or 2 and change the font size instead.
4. **Lower the refresh rate or resolution** on a high-resolution panel with a weak
   integrated GPU:
   ```lua
   hl.monitor({ output = "eDP-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
   ```
5. **On a laptop, check the power profile.** `powerprofilesctl set balanced` instead of
   `power-saver`, which can hold the GPU at its lowest clock and make animations
   stutter.

Leave `render.new_render_scheduling` off. Guides often recommend it for weak GPUs, but
on Hyprland 0.57.2 it froze the screen as soon as a live wallpaper was playing and frames
ran late.

## What MyOS already does

- Video wallpapers pause behind full-screen windows and switch to a still frame on
  battery. To keep them playing on battery, set `ON_BATTERY=play` in
  `~/.config/myos/wallpaper.conf`.
- Nothing is redrawn when nothing changes. There are no looping border or gradient
  animations, because those would keep the GPU awake.
- Tiled windows have no shadows, and videos and games are never see-through, so they
  skip blur completely.
- The login and lock screens use one blurred picture instead of live blur.
- Swap is compressed in memory (zram), which helps on machines with 4 GB.
