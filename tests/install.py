#!/usr/bin/env python3
"""Replaces a Linux with MyOS the way a person would: starts from the USB stick, joins a
Wi-Fi network, clicks "Install MyOS", answers its questions with key presses, pulls the
stick out, logs in and uses the new system.
    tests/install.py ISO OUTPUT_DIR uefi    a newer laptop: UEFI, NVMe disk, Hyprland session
    tests/install.py ISO OUTPUT_DIR bios    an older one: BIOS, SATA disk, 4 GB, light session
The desktop has to have the size of tests/vm.py: xvfb-run -s "-screen 0 1440x900x24"."""
import re
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

from vm import VM

iso, out, uefi = sys.argv[1], Path(sys.argv[2]), sys.argv[3] == "uefi"
out.mkdir(parents=True, exist_ok=True)
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(out / "disk.qcow2"), "60G"], check=True)
DISK = "/dev/nvme0n1" if uefi else "/dev/sda"
MACHINE = ["-action", "reboot=shutdown", "-drive", f"if=none,id=disk,file={out}/disk.qcow2,cache=unsafe,discard=unmap",
           "-device", "nvme,serial=1,drive=disk" if uefi else "ide-hd,drive=disk"]
if uefi:
    subprocess.run(["cp", "/usr/share/OVMF/OVMF_VARS_4M.fd", str(out / "vars.fd")], check=True)
    MACHINE += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
                "-drive", f"if=pflash,format=raw,file={out}/vars.fd"]
STICK = ["-drive", f"if=none,id=stick,format=raw,readonly=on,file={iso}", "-device", "usb-storage,drive=stick,bootindex=0,removable=on"]
MEMORY = "6G" if uefi else "4G"
PASSWORD, WIFI_PASSWORD = "Idly & Vada7!", "chai:4 Rupees"
SESSION = "hyprland" if uefi else "light"
failures = []


def check(name, ok, detail=""):
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + (f"\n     {detail}" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(name)
    return ok


def note(text):
    print("     " + text.replace("\n", "\n     "), flush=True)


def shot(name):
    subprocess.run(["import", "-window", "root", str(out / f"{name.replace(' ', '-')}.png")], check=False)


def wait(name, script, timeout=60, user=None):
    """Checks that a command succeeds before the time is up."""
    end = time.time() + timeout
    while True:
        code, text = vm.run(script, user=user)
        if code == 0 or time.time() > end:
            return check(name, code == 0, text[-1500:])
        time.sleep(1.5)


def running(name, user):
    return vm.run(f"pgrep -u {user} -f '(^|/){name}( |$)'")[0] == 0


# --- Reading a terminal window, through a door that kitty keeps shut otherwise
def readable_terminals(user):
    vm.run(f"printf '\\nallow_remote_control yes\\nlisten_on unix:/tmp/kitty\\n' >> /home/{user}/.config/kitty/kitty.conf")


def terminal(user):
    code, text = vm.run('for s in $(ls -t /tmp/kitty-*); do kitty @ --to unix:$s get-text 2>/dev/null && break; done', user=user)
    return re.sub(r"\s+", " ", text)


def expect(name, wanted, user, timeout=20):
    end = time.time() + timeout
    while time.time() < end:
        text = terminal(user)
        if wanted in text:
            return check(name, True)
        time.sleep(1)
    shot("problem-" + re.sub(r"\W+", "-", name))
    return check(name, False, f"waited for \"{wanted}\", the window says: {text[-1200:]}")


def answer(text):
    vm.type(text)
    vm.key("ret")
    time.sleep(0.5)


# --- Things a person does in both systems
LOGO, NETWORK, DOCK = (28 / 1440, 27 / 900), (1216 / 1440, 27 / 900), 850 / 900


def click_dock(position):
    """Clicks an icon of the dock, counted from the left with Launchpad as 0."""
    vm.mouse(0.5, 0.9995)
    time.sleep(1)
    vm.click((503 + 60 * position) / 1440, DOCK)
    time.sleep(0.5)
    vm.mouse(0.5, 0.45)


def menu_open(user, text=""):
    return vm.run(f"pgrep -u {user} -x rofi >/dev/null && pgrep -u {user} -ax rofi | grep -qF '{text}'")[0] == 0


def join_wifi(user, session):
    """Joins a Wi-Fi network with the menu of the network icon, first with a wrong password."""
    vm.run("""mkdir -p /etc/NetworkManager/conf.d /run/systemd/network
        printf '[keyfile]\\nunmanaged-devices=interface-name:wlan1\\n' > /etc/NetworkManager/conf.d/test.conf
        printf '[Match]\\nName=wlan1\\n[Network]\\nAddress=10.9.0.1/24\\nDHCPServer=yes\\n' > /run/systemd/network/10-ap.network
        nmcli general reload; ! command -v ufw >/dev/null || ufw allow in on wlan1 >/dev/null
        modprobe mac80211_hwsim radios=2; sleep 2
        cat > /run/ap.conf <<CONF
ap_scan=2
network={
    ssid="Home Wi-Fi"
    mode=2
    frequency=2412
    key_mgmt=WPA-PSK
    proto=RSN
    pairwise=CCMP
    psk="%s"
}
CONF
        wpa_supplicant -B -i wlan1 -c /run/ap.conf; systemctl restart systemd-networkd""" % WIFI_PASSWORD)
    wait(f"{session}: the computer sees the network", "nmcli -e no -t -f SSID device wifi list ifname wlan0 --rescan yes | grep -qx 'Home Wi-Fi'", 40)
    vm.click(*NETWORK)
    time.sleep(3)
    shot(f"{session}-wifi")
    if not check(f"{session}: a click on the network icon lists the networks", menu_open(user, "Wi-Fi networks")):
        return
    answer("home")
    time.sleep(2)
    check(f"{session}: it asks for the password", menu_open(user, "Password for Home Wi-Fi"))
    shot(f"{session}-wifi-password")
    answer("not the password")
    end = time.time() + 25
    while time.time() < end and not menu_open(user, "That did not work"):
        time.sleep(1)
    time.sleep(1)
    shot(f"{session}-wifi-wrong")
    check(f"{session}: it asks again after a wrong password", menu_open(user, "That did not work"), vm.run("pgrep -a rofi; journalctl -b -u NetworkManager --no-pager -o cat | tail")[1])
    answer(WIFI_PASSWORD)
    wait(f"{session}: the right password connects", "nmcli -g GENERAL.STATE device show wlan0 | grep -q '^100' && ip -4 address show wlan0 | grep -q 10.9.0.", 60)
    code, text = vm.run("nmcli -t -f NAME,TYPE connection | grep -c ':802-11-wireless$'")
    check(f"{session}: the wrong password was not kept", text == "1", text)
    vm.click(0.5, 0.45)


# --- The laptop as it is now: a Linux with its files, on volumes in the UEFI case
OLD = {True: f"""set -e
sgdisk -Z {DISK}; sgdisk -n1:0:+512M -t1:ef00 -n2:0:+1700M -n3:0:0 -t3:8e00 {DISK}; udevadm settle
mkfs.fat -F32 {DISK}p1; mkfs.ext4 -qF {DISK}p2; pvcreate -qffy {DISK}p3; vgcreate -q vgmint {DISK}p3
lvcreate -qy -L 2G -n swap_1 vgmint; lvcreate -qy -l 100%FREE -n root vgmint
mkswap -q /dev/vgmint/swap_1; mkfs.ext4 -q /dev/vgmint/root
mount /dev/vgmint/root /mnt; mkdir -p /mnt/home/asha; echo old > /mnt/home/asha/letter.txt; umount /mnt
mount {DISK}p1 /mnt; mkdir -p /mnt/EFI/ubuntu; echo old > /mnt/EFI/ubuntu/shimx64.efi; umount /mnt
efibootmgr -q -c -d {DISK} -p 1 -L ubuntu -l '\\EFI\\ubuntu\\shimx64.efi'""", False: f"""set -e
printf 'label: dos\\nsize=50G, type=83, bootable\\ntype=82\\n' | sfdisk -q {DISK}; udevadm settle
mkfs.ext4 -qF {DISK}1; mkswap -q {DISK}2
mount {DISK}1 /mnt; mkdir -p /mnt/home/asha; echo old > /mnt/home/asha/letter.txt; umount /mnt"""}[uefi]

vm = VM(out / "vm", *MACHINE, *STICK, memory=MEMORY)
try:
    vm.wait_for_agent()
    code, text = vm.run(OLD + "; sync")
    check("an older Linux is on the disk", code == 0, text)
    try:
        vm.run("systemctl --no-block poweroff")
    except (OSError, ValueError):
        pass  # the connection goes away with the machine
    vm.wait_until_off()
finally:
    vm.stop()

vm = VM(out / "vm", *MACHINE, *STICK, memory=MEMORY)
live = "live"
try:
    vm.wait_for_agent()
    wait("the stick starts the desktop", "pgrep -x waybar && pgrep -f '(^|/)qs '", 120)
    code, live_firmware = vm.run("pacman -Qq 2>/dev/null | grep -E 'firmware|regdb'")
    # As it is when somebody looked through the old files first.
    vm.run(f"udisksctl mount -b {'/dev/vgmint/root' if uefi else DISK + '1'}; swapon {'/dev/vgmint/swap_1' if uefi else DISK + '2'}")
    note(vm.run(f"lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS {DISK}")[1])
    code, text = vm.run("findmnt -rno TARGET | grep /run/media; swapon --noheadings --show=NAME | grep -v zram")
    check("the old system is in use", len(text.splitlines()) == 2, text)
    # So that this test can look inside the new system later.
    vm.run("""f=/usr/share/myos/install.json; jq '.packages += ["qemu-guest-agent"]' $f > /tmp/i.json && cat /tmp/i.json > $f""")
    readable_terminals(live)
    vm.link(False)
    time.sleep(12)
    join_wifi(live, "live system")

    click_dock(1)
    time.sleep(5)
    if not check("a click in the dock opens the installer", vm.run("pgrep -f '[m]yos-install'")[0] == 0):
        vm.run("setsid -f kitty myos-install >/dev/null 2>&1", user=live)
    expect("it says when the computer is offline", "not online", live, 60)
    shot("install-1-offline")
    vm.run("nmcli connection delete 'Home Wi-Fi'; pkill -f [a]p.conf; modprobe -r mac80211_hwsim")  # it leads nowhere
    vm.link(True)
    vm.run("for i in $(seq 40); do curl -sfo /dev/null https://archlinux.org && break; sleep 1; done")
    vm.key("ret")
    expect("it asks for a name", "Your user name", live, 40)
    answer("Asha K")
    expect("it refuses a name with a space", "Use only letters", live)
    answer("Asha")
    expect("it asks for a password", "Your password", live)
    answer("typo")
    answer("tpyo")
    expect("it notices a typing mistake", "not the same", live)
    answer(PASSWORD)
    answer(PASSWORD)
    expect("it asks for the country", "Your country", live)
    answer("india")
    expect("it shows what it will do", "Clock Asia/Kolkata", live)
    check("and that the disk will be erased", "everything on it will be erased" in terminal(live), terminal(live))
    shot("install-2-ready")
    check("nothing was changed so far", vm.run(f"lsblk -no FSTYPE {DISK} | grep -c ext4")[1] == ("2" if uefi else "1"))
    # With nobody at the keyboard the screen would lock during the installation.
    vm.run("sed -i 's/timeout = 360/timeout = 100/' /home/live/.config/hypr/hypridle.conf; pkill -x hypridle")
    vm.run("setsid -f hypridle >/dev/null 2>&1", user=live)
    answer("yes")
    started, cut, size, last, news = time.time(), False, "", None, time.time()
    while time.time() - started < 2700 and time.time() - news < 480:
        time.sleep(5)
        text = terminal(live)
        if "MyOS is installed" in text or "did not finish" in text:
            break
        size = vm.run("du -sm /mnt/var/cache/pacman/pkg 2>/dev/null | cut -f1")[1]
        if (text, size) != last:
            last, news = (text, size), time.time()
        if not cut and size.isdigit() and int(size) > 700:
            cut = True
            vm.link(False)
            wait(f"the network fails after {size} MB, and it waits", "pgrep -f '/usr/local/bin/[p]acstrap' && ! pgrep -x pacman", 120)
            time.sleep(20)
            shot("install-3-no-network")
            vm.link(True)
    if not check(f"it installs ({(time.time() - started) / 60:.0f} min)", "MyOS is installed" in text,
                 text[-1500:] + vm.run("tail -n 25 /var/log/archinstall/install.log")[1]):
        shot("install-problem")
        sys.exit(1)
    check("the network was cut on the way", cut)
    check("the screen did not lock meanwhile", vm.run("pidof hyprlock")[0] != 0)
    shot("install-4-done")
    vm.key("ret")
    check("Enter restarts the computer", vm.wait_until_off() == "guest-reset")
except Exception:
    shot("problem")
    note(vm.run("tail -n 40 /var/log/archinstall/install.log")[1])
    raise
finally:
    vm.stop()

# --- The new system, without the stick
user = "asha"


def log_in(name):
    code, text = vm.run("for i in $(seq 40); do pgrep -f [s]ddm-greeter && exit 0; sleep 2; done; systemctl status sddm", timeout=100)
    check(f"{name}: the login screen appears", code == 0, text)
    time.sleep(8)
    if name == "first start":
        shot("installed-login")
        answer("wrong")
        time.sleep(6)
        check("the login screen refuses a wrong password", vm.run("pgrep -u asha -x 'labwc|Hyprland'")[0] != 0)
    answer(PASSWORD)
    wait(f"{name}: the password starts the desktop", "pgrep -u asha -x 'labwc|Hyprland' && pgrep -u asha -x waybar && pgrep -u asha -f '(^|/)qs '", 90)
    time.sleep(12)


def boot():
    machine = VM(out / "vm", *MACHINE, memory=MEMORY, forward={8021: 9999})
    machine.wait_for_agent()
    return machine


def reachable(port):
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=6) as reply:
            return reply.status == 200
    except OSError:
        return False


def security():
    # The guest agent logs its commands, so the password hash itself stays out of them.
    find = "h=$(getent shadow asha | cut -d: -f2); "
    code, text = vm.run(find + 'grep -cF "$h" /etc/shadow')
    check("the search for saved passwords can find one", text == "1", text)
    code, text = vm.run(find + "getent passwd live; ls /etc/sddm.conf.d 2>/dev/null; grep -rsn 'NOPASSWD\\|!authenticate' /etc/sudoers /etc/sudoers.d | grep -v ':[0-9]*:[[:space:]]*#'; "
                        "awk -F: '$2 == \"\" {print \"no password: \" $1}' /etc/shadow; ls /etc/ssh/ssh_host_* 2>/dev/null; "
                        'grep -rlsF "$h" /etc /var /home /root /usr/share | grep -v "^/etc/shadow-*$"; journalctl --no-pager | grep -F "$h" | cut -c1-200')
    check("no live user, automatic login, passwordless account or saved password", text == "", text)
    check("sudo asks for the password", vm.run("sudo -n true", user=user)[0] != 0)
    code, text = vm.run("stat -c '%a %n' /home/asha; find / -xdev \\( -type f -o -type d ! -perm -1000 \\) -perm -0002 2>/dev/null | head")
    check("private home folder, nothing writable by everyone", text == "700 /home/asha", text)
    note("setuid programs: " + vm.run("find / -xdev -type f -perm -4000 -printf '%f '")[1])
    note("listening: " + vm.run("ss -tulnpH")[1])
    code, text = vm.run("ufw status verbose")
    check("the firewall is on", "Status: active" in text and "deny (incoming)" in text, text)
    vm.run("cd /var/empty && systemd-run --unit=web --collect python3 -m http.server 9999 && sleep 2")
    check("it blocks a connection from outside", not reachable(8021))
    vm.run("ufw allow 9999/tcp")
    check("and lets it through once allowed", reachable(8021))
    vm.run("ufw delete allow 9999/tcp; systemctl stop web")


def everyday():
    """What people do with a computer, with the mouse and the keyboard."""
    if not uefi:
        vm.click(0.2, 0.4, "right")
        time.sleep(1)
        shot("use-desktop-menu")
        vm.key("esc")

    # Every icon of the dock
    readable_terminals(user)
    for position, name in enumerate(("gnome-software", "thunar", "firefox", "kitty", "mousepad", "btop"), 1):
        click_dock(position)
        end = time.time() + 45
        while time.time() < end and not running(name, user):
            time.sleep(1)
        check(f"the dock opens {name}", running(name, user))
        time.sleep(15 if name == "gnome-software" else 5)
        shot(f"use-{position}-{name}")
        if name == "btop":
            text = terminal(user)
            check("the system monitor fits its window", "too small" not in text and "cpu" in text, text[-600:])
        if name == "firefox":
            time.sleep(20)  # the first start takes longer and shows a welcome page
            vm.key("ctrl+t")
            time.sleep(2)
            answer("https://example.com")
            time.sleep(8)
            shot("use-website")
            if uefi:
                wait("the browser opens a website", "hyprctl clients -j | jq -e 'any(.title | test(\"Example Domain\"))'", 30, user)
        vm.run(f"pkill -u {user} -f '(^|/)({'kitty' if name == 'btop' else name})( |$)'")
        time.sleep(3)

    # Files, opened with Enter in the file manager
    vm.run("""mkdir -p ~/Test && cd ~/Test && echo 'Dear Asha' > letter.txt
        ffmpeg -loglevel error -y -f lavfi -i testsrc2=s=640x360:d=40 -f lavfi -i sine=d=40 -pix_fmt yuv420p film.mp4
        ffmpeg -loglevel error -y -i film.mp4 -frames:v 1 photo.jpg; ffmpeg -loglevel error -y -i film.mp4 song.mp3
        python3 -c 'import zipfile; zipfile.ZipFile("parcel.zip", "w").write("letter.txt")'
        python3 - <<'PDF'
objects = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>", b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]>>"]
data, places = b"%PDF-1.4\\n", []
for i, body in enumerate(objects, 1):
    places.append(len(data)); data += b"%d 0 obj%sendobj\\n" % (i, body)
start = len(data)
data += b"xref\\n0 4\\n0000000000 65535 f \\n" + b"".join(b"%010d 00000 n \\n" % p for p in places) + b"trailer<</Size 4/Root 1 0 R>>\\nstartxref\\n%d\\n%%%%EOF" % start
open("invoice.pdf", "wb").write(data)
PDF""", user=user)
    for name in ("letter.txt", "photo.jpg", "film.mp4", "song.mp3", "invoice.pdf", "parcel.zip"):
        vm.run("setsid -f thunar ~/Test >/dev/null 2>&1", user=user)
        time.sleep(4)
        find = f"pgrep -u {user} -af 'Test/{name}|^/usr/bin/loupe' | grep -v pgrep"
        answer(name[:4])
        time.sleep(4)
        code, text = vm.run(find)
        if not check(f"Enter on {name} opens it", code == 0 and ("loupe" in text) == (name == "photo.jpg"), "meant for " + vm.run(f"xdg-mime query default $(xdg-mime query filetype ~/Test/{name}); ps -u {user} -o args= | tail -n 12", user=user)[1]):
            shot(f"problem-open-{name}")
        else:
            note(text.splitlines()[0][:120])
            time.sleep(3)
            shot(f"use-open-{name.split('.')[1]}")
            if name in ("film.mp4", "song.mp3"):
                playing = 'any(.[].info; .props?["media.class"]? == "Stream/Output/Audio" and .state == "running")'
                code, text = vm.run(f"pw-dump | jq -e '{playing}' || wpctl status", user=user)
                check(f"{name} can be heard", code == 0 and text == "true", text)
        vm.run(f"pkill -u {user} -f 'Test/{name}|^/usr/bin/loupe'; pkill -u {user} -x -i thunar")
        time.sleep(2)

    code, text = vm.run("gsettings get org.gnome.nm-applet disable-disconnected-notifications", user=user)
    check("the network applet keeps quiet", text == "true", text)

    # Sound
    code, text = vm.run("wpctl inspect @DEFAULT_AUDIO_SINK@ | grep node.name", user=user)
    check("there is a sound output", code == 0 and "auto_null" not in text, text)
    volume = lambda: vm.run("wpctl get-volume @DEFAULT_AUDIO_SINK@", user=user)[1]
    before = volume()
    vm.key("volumedown")
    vm.key("volumedown")
    time.sleep(1)
    check("the volume keys work", volume() != before and "Volume" in before, f"{before} -> {volume()}")
    code, text = vm.run("ffmpeg -loglevel error -y -i ~/Test/song.mp3 -t 5 /tmp/song.wav && timeout 20 pw-play /tmp/song.wav", user=user)
    check("sound plays", code == 0, text)

    vm.key("shift+print")
    wait("the screenshot key saves a picture", "ls ~/Pictures/Screenshots/*.png", 15, user)
    join_wifi(user, SESSION)

    # A USB stick
    stick = out / "stick"
    stick.mkdir(exist_ok=True)
    (stick / "HOLIDAY.TXT").write_text("beach")
    before = set(vm.run("lsblk -dnpo NAME")[1].split())
    vm.plug_in_stick(stick)
    time.sleep(6)
    new = sorted(set(vm.run("lsblk -dnpo NAME")[1].split()) - before)
    if check("the USB stick is recognised", len(new) == 1, str(new)):
        vm.key("meta_l+ret")
        time.sleep(5)
        answer(f"gio mount -d {new[0]}1")
        wait("it opens without a password", "cat /run/media/asha/*/HOLIDAY.TXT", 20)
        vm.run("setsid -f thunar /run/media/asha/* >/dev/null 2>&1", user=user)
        time.sleep(4)
        shot("use-usb-stick")
        vm.run(f"pkill -u {user} -x -i thunar")
        time.sleep(1)

    # An app from the store, started like any other
    vm.key("ctrl+l")
    answer("flatpak install -y flathub com.github.tchx84.Flatseal; echo flatpak says $?")
    if not expect("an app from Flathub installs without a password", "flatpak says 0", user, 900):
        note(terminal(user)[-600:])
    vm.run(f"pkill -u {user} -x kitty")
    time.sleep(2)
    vm.key("meta_l+spc")
    time.sleep(2)
    vm.type("flatseal")
    time.sleep(2)
    shot("use-spotlight")
    vm.key("ret")
    wait("Spotlight starts it", "pgrep -u asha -f [F]latseal", 40)
    time.sleep(6)
    shot("use-flatseal")
    vm.run(f"pkill -u {user} -f [F]latseal")
    time.sleep(2)

    # Updates
    vm.key("meta_l+spc")
    time.sleep(2)
    answer("system upd")
    if expect("System Update asks for the password", "password for asha", user, 30):
        answer(PASSWORD)
        end = time.time() + 600
        while time.time() < end and "Press Enter to close" not in terminal(user):
            if terminal(user).rstrip().endswith("[Y/n]"):
                vm.key("ret")
            time.sleep(3)
        shot("use-update")
        check("System Update finishes", "Everything is up to date" in terminal(user), terminal(user)[-1200:])
        vm.key("ret")
    time.sleep(2)

    vm.key("meta_l+slash")
    time.sleep(3)
    shot("use-shortcuts")
    check("Super+/ lists the shortcuts", menu_open(user, "Shortcuts"))
    vm.key("esc")
    code, text = vm.run("WINEDEBUG=-all timeout 280 wine cmd /c echo it works", user=user, timeout=300)
    check("a Windows program runs", "it works" in text, text[-600:])


def power(choice, reason):
    vm.click(*LOGO)
    time.sleep(3)
    shot(f"use-power-{reason}")
    answer(choice)
    check(f"\"{choice}\" in the menu of the logo works", vm.wait_until_off() == reason)


vm = boot()
try:
    log_in("first start")
    shot("installed-desktop")
    code, text = vm.run("cat /home/asha/.local/state/myos/session.log; cat /var/lib/sddm/state.conf")
    check("MyOS was preselected, not plain Hyprland", "session: " in text, text)
    code, text = vm.run("ls -d ~/{Desktop,Documents,Downloads,Music,Pictures,Videos}", user=user)
    check("the home folder has the usual folders", code == 0, text)
    code, text = vm.run("for p in waybar qs swaync; do pgrep -u asha -f \"(^|/)$p( |$)\" >/dev/null || echo missing $p; done")
    check("dock, bar and notifications run", text == "", text)
    code, text = vm.run("pacman -Q myos-desktop myos-theme wine vulkan-swrast && ! grep -q '^\\[myos\\]' /etc/pacman.conf && pacman -Sy >/dev/null && echo fine; pacman-conf --repo-list | sort | uniq -d")
    check("packages are in place and pacman still works", text.endswith("fine"), text)
    code, text = vm.run("grep -c NoExtract.*man /etc/pacman.conf; ls /usr/share/man/man1 | wc -l")
    check("the build machine's pacman settings stay out", text.startswith("0\n") and int(text.split()[1]) > 100, text)
    code, text = vm.run("pacman -Qq 2>/dev/null | grep -E 'firmware|regdb'")
    check("it has all the device files that the stick had", not set(live_firmware.split()) - set(text.split()), f"{live_firmware}\n--\n{text}")
    code, text = vm.run("systemctl --failed --no-legend")
    check("no failed services", text == "", text)
    code, text = vm.run("timedatectl show -p Timezone --value; cat /etc/hostname; findmnt -no FSTYPE,SIZE /; swapon --noheadings --show=NAME; id asha")
    note(text)
    check("clock, disk and user are as chosen", text.startswith("Asia/Kolkata\nmyos\next4") and "zram" in text and "wheel" in text, text)
    note("space used: " + vm.run("df -h --output=used,avail / | tail -1")[1])
    if uefi:
        code, text = vm.run("efibootmgr")
        note(text)
        current = re.search(r"BootCurrent: (\w+)", text)
        check("the firmware starts MyOS from its own entry", bool(current) and f"Boot{current[1]}* MyOS" in text, text)
    code, text = vm.run("grep -q '^GRUB_DEFAULT=0$' /etc/default/grub && grep -q '^GRUB_SAVEDEFAULT=false$' /etc/default/grub && grep -q '^GRUB_TIMEOUT=0$' /etc/default/grub && grep -q '^GRUB_TIMEOUT_STYLE=hidden$' /etc/default/grub && echo fine")
    check("GRUB boots the Arch Linux entry direct", text.strip() == "fine", text)
    code, text = vm.run("grep -q '^DisplayServer=wayland$' /usr/lib/sddm/sddm.conf.d/myos.conf && grep -q '^CompositorCommand=/usr/bin/labwc$' /usr/lib/sddm/sddm.conf.d/myos.conf && echo fine")
    check("the greeter runs on Wayland with labwc, not Xorg", text.strip() == "fine", text)
    code, text = vm.run("grep -q 'hwdec=no' /usr/bin/myos-wallpaper && grep -q 'width: Screen.width' /usr/share/sddm/themes/myos/Main.qml && echo fine")
    check("wallpaper decodes on CPU and the greeter sizes to the screen", text.strip() == "fine", text)
    code, text = vm.run("journalctl -b -p 3 --no-pager -o cat | sort | uniq -c | sort -rn | head -15; coredumpctl list --no-legend --no-pager")
    note("errors in the log:\n" + text)
    security()
    if uefi:  # No GPU here, so it chose the light session. Laptops with one get Hyprland.
        vm.run("loginctl terminate-user asha; systemctl stop sddm; runuser -l asha -c 'myos-tier balanced'; "
               "sed -i 's|^Session=.*|Session=/usr/share/wayland-sessions/myos-hyprland.desktop|' /var/lib/sddm/state.conf; systemctl start sddm")
        log_in("Hyprland session")
        shot("installed-hyprland")
        check("this is Hyprland", vm.run("pgrep -u asha -x Hyprland")[0] == 0)
        # The processor draws everything here. Glass keeps QEMU so busy that it loses key presses.
        vm.run("myos-tier potato", user=user)
        time.sleep(4)
    everyday()
    # Setting up a machine that is reached over SSH must not lock its owner out.
    code, text = vm.run("pacman -S --noconfirm --needed openssh >/dev/null 2>&1; systemctl enable --now sshd; systemctl disable ufw; ufw disable; "
                        "myos-setup --no-drivers asha; systemctl is-enabled ufw; grep ^ENABLED /etc/ufw/ufw.conf; ufw show added", timeout=300)
    check("the firewall keeps SSH open where it is in use", "allow 22/tcp" in text and "ENABLED=yes" in text, text)
    power("Restart", "guest-reset")
    vm = boot()
    log_in("after the restart")
    check("files are still there", vm.run("cat /home/asha/Test/letter.txt")[1] == "Dear Asha")
    power("Shut down", "guest-shutdown")
except Exception:
    shot("problem")
    raise
finally:
    vm.stop()

print(f"\n{len(failures)} failure(s)" + (": " + ", ".join(failures) if failures else ""))
sys.exit(bool(failures))
