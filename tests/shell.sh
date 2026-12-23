#!/usr/bin/env bash
# Starts the panels under a headless compositor and fails on any warning about our
# own files. Runs as a normal user on Arch; no display or GPU needed.
#   tests/shell.sh [SCREENSHOT]
set -uo pipefail
cd "$(dirname "$0")/.." || exit
root=$PWD logs=$(mktemp -d)
export XDG_RUNTIME_DIR=$logs/run HOME=$logs/home PATH=$root/bin:$PATH
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 WLR_HEADLESS_OUTPUTS=1
export QT_QUICK_BACKEND=software QT_QPA_PLATFORM=wayland GSK_RENDERER=cairo GTK_A11Y=none MYOS_TIER=${MYOS_TIER:-potato}
mkdir -p "$XDG_RUNTIME_DIR" "$HOME/.config"; chmod 700 "$XDG_RUNTIME_DIR"
cp -R config/. "$HOME/.config/"
echo : > "$HOME/.config/labwc/autostart"

cat > "$logs/panels.sh" <<PANELS
qs -p "$root/shell" > "$logs/quickshell.log" 2>&1 &
waybar -c "$HOME/.config/waybar/labwc.jsonc" > "$logs/waybar.log" 2>&1 &
swaync > "$logs/swaync.log" 2>&1 &
sleep 6
grim "$logs/panels.png"
swaync-client -op -sw > /dev/null 2>&1; sleep 2
grim "$logs/control-centre.png"
swaync-client -cp -sw > /dev/null 2>&1
for view in "combi spotlight" "drun launchpad"; do
    set -- \$view
    timeout 4 rofi -show \$1 -theme \$2 > "$logs/rofi-\$2.log" 2>&1 & sleep 2.5
    grim "$logs/\$2.png"; wait \$!
done
pgrep -x waybar > /dev/null || echo "error: waybar died" >> "$logs/waybar.log"
kill \$LABWC_PID
PANELS
timeout 60 dbus-run-session -- labwc -s "bash $logs/panels.sh" > "$logs/labwc.log" 2>&1

failed=0
for log in "$logs"/*.log; do
    # Services that do not exist in a container are not our fault.
    bad=$(grep -iE 'error|warn|unknown|not found|failed|critical|\.qml' "$log" |
        grep -viE 'dbus|d-bus|upower|bluez|bluetooth|networkmanager|pipewire|pulse|wireplumber|udev|libinput|backlight|power-profiles|rfkill|portal|configuration loaded|hyprland|session bus|icon theme|a11y|libseat|drm|xwayland|gsettings|settings schema|battery|mpris|screenshot|playerctl')
    echo "--- $(basename "$log")"; tail -n 25 "$log"
    if [[ -n $bad ]]; then printf 'PROBLEM in %s:\n%s\n' "$(basename "$log")" "$bad"; failed=1; fi
done
[[ -z ${1:-} ]] || { mkdir -p "$1"; cp "$logs"/*.png "$1"/ 2>/dev/null; }
exit $failed
