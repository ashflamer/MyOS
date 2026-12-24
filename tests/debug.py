import subprocess, sys, time
from pathlib import Path
from vm import VM
iso, out = sys.argv[1], Path(sys.argv[2])
P = "chai:4 Rupees"
vm = VM(out / "vm", "-cdrom", iso, "-boot", "d")
def say(title, r): print(f"\n### {title}: rc {r[0]}\n{r[1][-5000:]}", flush=True)
vm.wait_for_agent()
for i in range(60):
    if vm.run("pgrep -x waybar && pgrep -f '(^|/)qs '")[0] == 0: break
    time.sleep(2)
time.sleep(5)
say("setup", vm.run("""mkdir -p /etc/NetworkManager/conf.d /run/systemd/network
printf '[keyfile]\\nunmanaged-devices=interface-name:wlan1\\n' > /etc/NetworkManager/conf.d/test.conf
printf '[Match]\\nName=wlan1\\n[Network]\\nAddress=10.9.0.1/24\\nDHCPServer=yes\\n' > /run/systemd/network/10-ap.network
nmcli general reload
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
wpa_supplicant -B -i wlan1 -c /run/ap.conf -f /run/ap.log; systemctl start systemd-networkd; sleep 6; networkctl status wlan1 --no-pager; networkctl; ss -ulpn; nmcli device; ls /usr/lib/systemd/network""" % P))
say("list", vm.run("nmcli device wifi list ifname wlan0 --rescan yes"))
LOG = "journalctl --no-pager -o short-monotonic --since -70s -u NetworkManager -u wpa_supplicant -u systemd-networkd | cut -c1-230 | grep -v 'state change\\|dispatcher' | tail -n 60; echo; nmcli -f NAME,TYPE,STATE connection; tail -n 12 /run/ap.log"
def forget(): vm.run("nmcli connection delete 'Home Wi-Fi'; sleep 2")
def attempt(title, cmd):
    t = time.time()
    r = vm.run(cmd, user="live", timeout=100)
    say(f"{title} ({time.time() - t:.0f} s)", r)
    say("log", vm.run(LOG))
attempt("ask, right", f"nmcli --ask -w 45 device wifi connect 'Home Wi-Fi' <<< '{P}'")
forget()
attempt("argument, right", f"nmcli -w 45 device wifi connect 'Home Wi-Fi' password '{P}'")
forget()
attempt("ask, wrong", "nmcli --ask -w 45 device wifi connect 'Home Wi-Fi' <<< 'not the password'")
forget()
attempt("ask, right after wrong", f"nmcli --ask -w 45 device wifi connect 'Home Wi-Fi' <<< '{P}'")
forget()

# Sleep in the light session
import re
src = Path("tests/live.py").read_text()
SLEEP = re.search(r'SLEEP = """(.*?)"""', src, re.S).group(1).encode().decode("unicode_escape")
def look(name):
    subprocess.run(["import", "-window", "root", str(out / f"{name}.png")]); return out / f"{name}.png"
def detail(picture):
    return 1000 * float(subprocess.run(["convert", str(picture), "-crop", "330x900+0+0", "+repage", "(", "+clone", "-blur", "0x4", ")", "-compose", "difference",
                                        "-composite", "-colorspace", "gray", "-format", "%[fx:standard_deviation]", "info:"], capture_output=True, text=True, check=True).stdout)
vm.run("echo live:secret | chpasswd")
vm.run("setsid -f kitty >/dev/null 2>&1; setsid -f thunar >/dev/null 2>&1; sleep 4", user="live")
def turns(title, n):
    bad = 0
    for i in range(n):
        a = detail(look("sleep-a"))
        vm.run(SLEEP, timeout=30)
        for _ in range(40):
            if vm.run("test -s /run/asleep")[0] == 0: break
            time.sleep(0.3)
        time.sleep(0.5)
        b = detail(look("sleep-b")); asleep = vm.run("cat /run/asleep")[1]
        vm.run("touch /run/wake"); time.sleep(3)
        vm.type("secret"); vm.key("ret"); time.sleep(4)
        ok = asleep.isdigit() and b < a / 10
        bad += not ok
        print(f"{title} {i}: {a:.2f} {b:.2f} {asleep} {'ok' if ok else 'BAD'} still locked: {vm.run('pidof hyprlock')[1]}", flush=True)
    print(f"{title}: {bad} of {n} bad", flush=True)
turns("old lock", 14)
fixed = Path("bin/myos-lock").read_text()
vm.run(f"cat > /usr/bin/myos-lock <<'EOS'\n{fixed}\nEOS")
turns("new lock", 25)
vm.stop()
