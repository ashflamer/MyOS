import shlex, subprocess, sys, time
from pathlib import Path
from vm import VM
iso, out = sys.argv[1], Path(sys.argv[2])
def look(name): subprocess.run(["import", "-window", "root", str(out / f"{name}.png")])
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
LOG = "journalctl --no-pager -o short-monotonic --since @$(cat /run/since) -u NetworkManager -u wpa_supplicant -u systemd-networkd | cut -c1-230 | grep -v 'state change\\|dispatcher' | tail -n 45; echo; nmcli -f NAME,TYPE,STATE connection; tail -n 12 /run/ap.log"
def forget(): vm.run("nmcli connection delete 'Home Wi-Fi'; sleep 2")
def attempt(title, cmd):
    t = time.time()
    vm.run("journalctl --rotate -q; date +%s > /run/since")
    r = vm.run("systemd-run --user --pipe --wait -q bash -c " + shlex.quote(cmd), user="live", timeout=100)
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


# The menu itself
vm.run("""cat > /usr/bin/myos-menu <<'EOS'\n""" + Path("bin/myos-menu").read_text().replace("<<<\"$password\" >/dev/null 2>&1", "<<<\"$password\" >>/tmp/menu.log 2>&1") + "\nEOS")
def menu(): return vm.run("pgrep -ax rofi | cut -c1-300")[1]
vm.click(1216 / 1440, 27 / 900); time.sleep(3)
print("menu:", menu()[:400]); look("wifi-1")
def answer(t): vm.type(t); vm.key("ret")
answer("home"); time.sleep(2); print("menu:", menu()[:400])
answer("not the password"); 
for i in range(60):
    if "did not work" in menu(): break
    time.sleep(1)
time.sleep(1); print(i, "s, menu:", menu()[:400]); look("wifi-2")
say("log", vm.run("cat /tmp/menu.log;" + LOG))
answer(P); time.sleep(20); look("wifi-3"); print("menu:", menu()[:400])
say("log", vm.run("cat /tmp/menu.log; nmcli device; ip -4 a;" + LOG))
vm.stop()
