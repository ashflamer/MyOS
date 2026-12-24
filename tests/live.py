#!/usr/bin/env python3
"""Boots the ISO and uses the desktop the way a person would.
    tests/live.py ISO OUTPUT_DIR
Needs qemu, KVM and an X display (xvfb-run is enough)."""
import json
import re
import subprocess
import sys
import time
from pathlib import Path

from vm import VM

iso, out = sys.argv[1], Path(sys.argv[2])
vm = VM(out / "vm", "-cdrom", iso, "-boot", "d")
failures = []
# What bin/, config/ and shell/ start by name.
PROGRAMS = """awww blueman-manager brightnessctl btop cliphist eglinfo ffmpeg firefox flock file-roller grim
hypridle hyprlock hyprpicker hyprsunset imv jq kitty lspci mousepad mpv mpvpaper nm-connection-editor nmcli notify-send
nwg-look pavucontrol playerctl qt6ct rofi satty slurp swayidle swaync-client thunar waybar wl-copy wl-paste wlopm wpctl""".split()


def check(name, ok, detail=""):
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + (f"\n     {detail}" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(name)


def user(script, **kw):
    return vm.run(script, user="live", **kw)


def shot(name):
    started = time.time()
    code, text = user("timeout -k 1 25 grim -t png /tmp/shot.png")
    print(f"     {name}: grim took {time.time() - started:.1f} s", flush=True)
    if code == 0:
        vm.fetch("/tmp/shot.png", out / f"{name}.png")
        return
    subprocess.run(["import", "-window", "root", str(out / f"{name}.png")], check=False)
    check(f"screenshot of {name}", False, text or "grim hangs; the picture was taken from outside the machine")


def wait(what, script, timeout=60, as_user=True):
    end = time.time() + timeout
    text = ""
    while time.time() < end:
        code, text = vm.run(script, user="live" if as_user else None)
        if code == 0:
            check(what, True)
            return True
        time.sleep(1.5)
    check(what, False, text[-1500:])
    return False


def clients():
    code, text = user("hyprctl clients -j")
    try:
        return json.loads(text)
    except ValueError:
        return []


def look(name):
    """The display as seen from outside the machine."""
    subprocess.run(["import", "-window", "root", str(out / f"{name}.png")], check=False)
    return out / f"{name}.png"


def detail(picture):
    """How much text and sharp edges the left of the display has. The lock screen has none there."""
    return 1000 * float(subprocess.run(["convert", str(picture), "-crop", "330x900+0+0", "+repage", "(", "+clone", "-blur", "0x4", ")", "-compose", "difference",
                                        "-composite", "-colorspace", "gray", "-format", "%[fx:standard_deviation]", "info:"], capture_output=True, text=True, check=True).stdout)


# Takes the place of the last step of going to sleep: everything stops, as it would,
# but the machine stays on so that its display can be looked at.
SLEEP = """cat > /run/sleep.sh <<'SH'
pkill -STOP -x 'Hyprland|labwc|hyprlock'
pidof hyprlock > /run/asleep || echo unlocked > /run/asleep
for i in $(seq 200); do [ -e /run/wake ] && break; sleep 0.1; done
pkill -CONT -x 'Hyprland|labwc|hyprlock'
SH
d=/run/systemd/system/systemd-suspend.service.d; mkdir -p $d; rm -f /run/asleep /run/wake
printf '[Service]\\nExecStart=\\nExecStart=/bin/sh /run/sleep.sh\\n' > $d/test.conf
systemctl daemon-reload; systemctl suspend"""


def sleep(session, turn):
    """What is on the display when the computer falls asleep is the first thing to see when it wakes up."""
    desktop = look(f"sleep-{session}-{turn}-before")
    vm.run(SLEEP)
    wait(f"{session}: going to sleep works ({turn})", "test -s /run/asleep", 20, as_user=False)
    time.sleep(0.5)
    asleep = look(f"sleep-{session}-{turn}")
    vm.run("touch /run/wake")
    time.sleep(3)
    before, then = detail(desktop), detail(asleep)
    print(f"     sharp detail on the display: {before:.2f}, asleep {then:.2f}")
    check(f"{session}: nothing of the desktop is on display when the computer sleeps ({turn})",
          vm.run("cat /run/asleep")[1].isdigit() and then < before / 10, f"detail {before:.2f} before, {then:.2f} asleep")
    vm.type("secret")
    vm.key("ret")
    wait(f"{session}: the password unlocks it after waking up ({turn})", "! pidof hyprlock", 15)
    time.sleep(1)


def lock_screen(session):
    """The lock screen covers the desktop, refuses a wrong password and survives a crash."""
    vm.run("echo live:secret | chpasswd")
    terminals = "pgrep -xc kitty"
    before = user(terminals)[1]
    vm.key("meta_l+l")
    locked = wait(f"{session}: Super+L locks the screen", "grep -q onLockLocked $XDG_RUNTIME_DIR/myos-lock.log && pidof hyprlock", 15)
    time.sleep(2)
    look(f"lock-{session}")
    if locked:
        vm.key("meta_l+ret")
        vm.key("meta_l+spc")
        time.sleep(3)
        check(f"{session}: shortcuts do nothing on the lock screen", user(terminals)[1] == before and user("pgrep -x rofi")[0] != 0)
        for _ in range(12):  # what those shortcuts may have typed
            vm.key("backspace")
        vm.type("wrong")
        vm.key("ret")
        time.sleep(4)
        check(f"{session}: a wrong password is refused", user("pidof hyprlock")[0] == 0)
        old = user("pidof hyprlock")[1]
        user("pkill -9 -x hyprlock")
        time.sleep(0.5)
        vm.key("meta_l+ret")
        look(f"lock-{session}-crashed")
        wait(f"{session}: a crashed lock screen comes back", f"p=$(pidof hyprlock) && [ $p != {old} ] && grep -c onLockLocked $XDG_RUNTIME_DIR/myos-lock.log | grep -qx 2", 15)
        check(f"{session}: nothing opened while it was gone", user(terminals)[1] == before)
        time.sleep(3)
        for _ in range(12):
            vm.key("backspace")
        vm.type("secret")
        vm.key("ret")
        wait(f"{session}: the right password unlocks", "! pidof hyprlock", 15)
        time.sleep(1)
        user("setsid -f kitty >/dev/null 2>&1")  # the desktop works again
        wait(f"{session}: the desktop is back", f"[ $({terminals}) -gt {before} ]", 15)
        user("pkill -x kitty")
        for turn in (1, 2, 3):
            sleep(session, turn)
    vm.run("passwd -d live")
    vm.key("meta_l+l")
    wait(f"{session}: it locks without a password too", "grep -q onLockLocked $XDG_RUNTIME_DIR/myos-lock.log && pidof hyprlock", 15)
    time.sleep(2)
    vm.key("ret")
    wait(f"{session}: Enter alone opens the live system again", "! pidof hyprlock", 15)
    time.sleep(1)


def report():
    for title, script in {
        "session.log": "tail -n 40 /home/live/.local/state/myos/session.log",
        "failed units": "systemctl --failed --no-legend",
        "coredumps": "coredumpctl list --no-pager --no-legend | tail",
        "journal": "journalctl -b -p 4 --no-pager -o cat | grep -viE 'acpi|kvm|dmar' | sort | uniq -c | sort -rn | head -40",
        "hyprland": "cat /run/user/1000/hypr/*/hyprland.log 2>/dev/null | grep -iE 'err|warn|crit' | sort | uniq -c | sort -rn | head -30",
    }.items():
        print(f"--- {title}\n{vm.run(script)[1]}", flush=True)


try:
    vm.wait_for_agent()
    wait("login and session start", "pgrep -x 'labwc|Hyprland'", 120)

    # 1. The automatic choice. This VM draws on the CPU, so it must be labwc.
    code, text = user("cat ~/.local/state/myos/tier; pgrep -xl 'labwc|Hyprland'")
    check("no GPU: picks labwc and the potato tier", "labwc" in text and "potato" in text, text)
    for name in ("waybar", "qs", "swaync", "awww-daemon"):
        wait(f"light session runs {name}", f"pgrep -f '(^|/){name}( |$)'")
    wait("light session has a password prompt agent", "pgrep -f '[p]olkit-mate-authentication'", 15)
    wait("light session can share the screen", "systemctl --user restart xdg-desktop-portal && systemctl --user is-active xdg-desktop-portal-wlr"
         " && ! systemctl --user is-active xdg-desktop-portal-hyprland", 30)
    time.sleep(6)
    shot("light-desktop")

    code, text = user("for p in %s; do command -v $p >/dev/null || echo $p; done" % " ".join(PROGRAMS))
    check("every program the desktop calls is installed", text == "", text)
    code, text = user("df --output=avail -m ~ | tail -1")
    check("the live system has room for files", int(text) > 1024, f"{text} MB")

    lock_screen("light")
    # Nobody on the same network may reach the live system, whose user has no password.
    code, text = vm.run("ss -tulnpH | awk '$5 !~ /^(127\\.|\\[::1\\])/ && $5 !~ /%lo:/'")
    print("     open to the network:", text or "nothing")
    check("no remote login on the live system", "sshd" not in text and ":22 " not in text, text)

    # 2. Hyprland, with the effects on.
    vm.run("sed -i s/Session=.*/Session=myos-hyprland/ /etc/sddm.conf.d/live.conf; "
           "runuser -l live -c 'myos-tier balanced'; sleep 1; systemctl restart sddm", timeout=60)
    wait("Hyprland starts", "pgrep -x Hyprland && hyprctl version", 90)
    code, text = user("hyprctl configerrors")
    check("no config errors", code == 0 and "error" not in text.lower(), text)
    for name in ("waybar", "qs", "swaync", "hypridle", "mpvpaper"):
        wait(f"Hyprland session runs {name}", f"pgrep -f '(^|/){name}( |$)'")
    wait("dock, clock and bar are on screen",
         "hyprctl layers -j | jq -e '[.. | .namespace? // empty] | contains([\"myos-dock\", \"myos-clock\", \"waybar\"])'")
    wait("Hyprland session has a password prompt agent", "pgrep -f '[p]olkit-mate-authentication'", 15)
    wait("screen sharing service runs", "systemctl --user restart xdg-desktop-portal && systemctl --user is-active xdg-desktop-portal-hyprland", 30)
    code, text = user("hyprctl monitors -j | jq -r '.[0] | \"\\(.width)x\\(.height)\"'")
    check("screen has the size of the VM window", text == f"{vm.WIDTH}x{vm.HEIGHT}", text)
    time.sleep(5)
    shot("desktop")

    vm.key("meta_l+spc")
    wait("Super+Space opens Spotlight", "pgrep -x rofi", 15)
    time.sleep(1)
    vm.type("ter")
    time.sleep(1.5)
    shot("spotlight")
    vm.key("esc")
    time.sleep(1)
    vm.key("meta_l+a")
    time.sleep(2.5)
    shot("launchpad")
    vm.key("esc")
    time.sleep(1)
    vm.key("meta_l+esc")
    time.sleep(2)
    shot("power-menu")
    vm.key("esc")
    time.sleep(1)
    # The live user has no password, and then there is nothing to ask for.
    vm.run("echo live:secret | chpasswd")
    user("""hyprctl dispatch 'hl.dsp.exec_cmd("pkexec touch /root/asked")'""")
    if wait("a password prompt opens", "hyprctl clients -j | jq -e 'any(.class | test(\"polkit\"))'", 20):
        time.sleep(2)
        shot("password")
        vm.type("secret")
        vm.key("ret")
        wait("the password is accepted", "test -e /root/asked", 15, as_user=False)
    vm.run("passwd -d live")
    time.sleep(1)

    vm.key("meta_l+w")
    time.sleep(3)
    shot("wallpapers")
    vm.key("esc")
    time.sleep(1)

    vm.key("meta_l+ret")
    wait("Super+Return opens a terminal", "hyprctl clients -j | jq -e 'any(.class == \"kitty\")'", 30)
    time.sleep(4)
    vm.type("fastfetch")
    vm.key("ret")
    time.sleep(1.5)
    vm.key("meta_l+e")
    wait("Super+E opens Files", "hyprctl clients -j | jq -e 'any(.class | test(\"thunar\"; \"i\"))'", 30)
    user("setsid -f mousepad >/dev/null 2>&1")
    wait("a third window opens", "hyprctl clients -j | jq -e 'length >= 3'", 30)
    time.sleep(2)
    shot("windows")

    vm.mouse(0.5, 0.9995)
    time.sleep(0.8)
    vm.mouse(0.47, 0.95)
    time.sleep(1.2)
    shot("dock")
    vm.mouse(0.5, 0.4)
    time.sleep(1)

    before = next((c["address"] for c in clients() if c.get("focusHistoryID") == 0), None)
    vm.press("meta_l")
    vm.key("tab")
    time.sleep(1.5)
    vm.key("tab")
    time.sleep(1)
    shot("switcher")
    vm.release("meta_l")
    time.sleep(1)
    after = next((c["address"] for c in clients() if c.get("focusHistoryID") == 0), None)
    check("Super+Tab switches window on release", before != after and after is not None, f"{before} -> {after}")
    code, text = user("hyprctl layers -j")
    check("the switcher closes", "myos-switcher" not in text)

    vm.key("meta_l+m")
    time.sleep(1)
    parked = [c for c in clients() if c["workspace"]["name"] == "special:minimized"]
    check("Super+M minimises", len(parked) == 1, json.dumps([c["workspace"] for c in clients()]))

    vm.key("meta_l+2")
    time.sleep(1)
    code, text = user("hyprctl activeworkspace -j | jq .id")
    check("Super+2 changes workspace", text == "2", text)
    vm.key("meta_l+1")
    time.sleep(1)
    vm.key("meta_l+n")
    wait("Super+N opens the control centre", "hyprctl layers -j | grep -q swaync-control-center", 8)
    time.sleep(2)
    shot("control-centre")
    vm.key("meta_l+n")
    time.sleep(1)

    lock_screen("hyprland")

    for tier in ("ultra", "lite", "potato"):
        user(f"myos-tier {tier}")
        time.sleep(4)
        code, text = user("hyprctl configerrors; pgrep -x Hyprland >/dev/null && echo alive")
        check(f"tier {tier} applies", "alive" in text and "error" not in text.lower(), text)
        if tier == "ultra":
            shot("ultra")
    user("myos-tier balanced")

    # Not ours: labwc lacks Hyprland's shortcuts, a VM lacks bluetooth and a battery,
    # and Arch is sometimes a day late rebuilding Quickshell for a new Qt.
    noise = re.compile("GlobalShortcut|global_shortcuts|qt.qpa.services|qt.dbus|built against Qt|bluetooth|batteries", re.I)
    # Every session so far has left its log here. No log at all is a failure too.
    code, text = user("cat $XDG_RUNTIME_DIR/quickshell/by-id/*/log.log")
    bad = [line for line in text.splitlines() if re.search(" (WARN|ERROR)", line) and not noise.search(line)]
    check("dock, clock and switcher log no warnings", bool(text) and code == 0 and not bad, "\n     ".join(bad[-25:]) or text[-500:])
    code, text = user("timeout 5 waybar 2>&1; for f in spotlight launchpad; do timeout 2 rofi -show drun -theme $f 2>&1; done")
    bad = [line for line in text.splitlines() if re.search("error|warning", line, re.I) and not noise.search(line)]
    check("bar and launcher log no warnings", "Bar configured" in text and not bad, "\n     ".join(bad[-25:]) or text[-500:])

    code, text = user("cat ~/.local/state/myos/session.log")
    check("the session writes a log", "session: hyprland" in text, text)

    # 3. The login screen: switch autologin off and look at it.
    vm.run("rm /etc/sddm.conf.d/live.conf; systemctl restart sddm", timeout=60)
    wait("login screen appears", "pgrep -f [s]ddm-greeter", 60, as_user=False)
    time.sleep(8)
    code, text = vm.run("journalctl -b -u sddm --no-pager -o cat | tail -30; journalctl -b --no-pager -o cat _COMM=sddm-greeter-qt | tail")
    check("login theme loads without errors", "Main.qml" not in text or "rror" not in text, text)
finally:
    try:
        report()
    except Exception as e:  # the guest may be gone
        print("no report:", e)
    (out / "vm" / "host.txt").write_text("\n".join(failures))
    if vm.process.poll() is None:
        subprocess.run(["import", "-window", "root", str(out / "login.png")], check=False)
    vm.stop()

print(f"\n{len(failures)} failure(s)" + (": " + ", ".join(failures) if failures else ""))
sys.exit(bool(failures))
