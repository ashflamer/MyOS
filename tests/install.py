#!/usr/bin/env python3
"""Installs MyOS from the ISO onto an empty disk, restarts from that disk and logs
in by typing the password.
    tests/install.py ISO OUTPUT_DIR"""
import json
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

from vm import VM

iso, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
disk = out / "disk.qcow2"
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disk), "40G"], check=True)
subprocess.run(["cp", "/usr/share/OVMF/OVMF_VARS_4M.fd", str(out / "vars.fd")], check=True)
UEFI = ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
        "-drive", f"if=pflash,format=raw,file={out}/vars.fd",
        "-drive", f"file={disk},if=virtio,cache=unsafe,discard=unmap"]
failures = []


def check(name, ok, detail=""):
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + (f"\n     {detail}" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(name)


def reachable(port):
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/", timeout=6) as reply:
            return reply.status == 200
    except OSError:
        return False


def size(value, unit):
    return {"value": value, "unit": unit, "sector_size": {"value": 512, "unit": "B"}}


def partition(ident, start, length, fs, mountpoint, flags):
    return {"obj_id": ident, "status": "create", "type": "primary", "start": start, "size": length, "fs_type": fs,
            "mountpoint": mountpoint, "mount_options": [], "flags": flags, "btrfs": [], "dev_path": None}


vm = VM(out / "vm", *UEFI, "-cdrom", iso, "-boot", "d")
try:
    vm.wait_for_agent()
    # What a person picks in the menus: the disk and a user.
    code, text = vm.run("cat /usr/share/myos/install.json")
    config = json.loads(text)
    config["packages"].append("qemu-guest-agent")  # so that this test can look inside later
    config["disk_config"] = {"config_type": "default_layout", "device_modifications": [{"device": "/dev/vda", "wipe": True, "partitions": [
        partition("2c3fa2d5-2c79-4fab-86ec-22d0ea1543c0", size(1, "MiB"), size(1, "GiB"), "fat32", "/boot", ["boot", "esp"]),
        partition("3e7018a0-363b-4d05-ab83-8e82d13db208", size(1025, "MiB"), size(38, "GiB"), "ext4", "/", [])]}]}
    hashed = subprocess.run(["openssl", "passwd", "-6", "secret"], capture_output=True, text=True, check=True).stdout.strip()
    creds = {"users": [{"username": "asha", "enc_password": hashed, "sudo": True}], "root_enc_password": hashed}
    for name, data in (("config", config), ("creds", creds)):
        vm.run(f"cat > /tmp/{name}.json <<'JSON'\n{json.dumps(data)}\nJSON")
    vm.run("for i in $(seq 30); do curl -sfo /dev/null https://archlinux.org && break; sleep 2; done", timeout=90)
    started = time.time()
    vm.run("systemd-run --unit=install --collect -p StandardOutput=file:/tmp/install.log -p StandardError=file:/tmp/install.log "
           "bash -c 'archinstall --config /tmp/config.json --creds /tmp/creds.json --silent --skip-wifi-check; echo exit $?'")
    while time.time() - started < 2400:
        time.sleep(10)
        code, text = vm.run("grep -a '^exit' /tmp/install.log")
        if code == 0:
            break
    check(f"archinstall finishes ({(time.time() - started) / 60:.0f} min)", text == "exit 0",
          vm.run("tail -c 2500 /tmp/install.log; tail -n 25 /var/log/archinstall/install.log")[1])
    if failures:
        sys.exit(1)
    print(vm.run("grep -aiE 'keyring|pacman-key|trust|not installed' /var/log/archinstall/install.log | cut -c1-200 | tail -n 25; tail -n 8 /mnt/etc/pacman.conf; ls -A /mnt/home/asha/.config")[1])
    code, text = vm.run("grep -c NoExtract.*man /mnt/etc/pacman.conf; ls /mnt/usr/share/man/man1 | wc -l")
    check("the build machine's pacman settings stay out", text.startswith("0\n") and int(text.split()[1]) > 100, text)
    vm.run("sync; umount -R /mnt")
    try:
        vm.run("systemctl poweroff", timeout=20)
    except (OSError, ValueError):
        pass  # the connection goes away with the machine
    vm.process.wait(90)
except Exception as error:
    print("FAIL", error)
    print(vm.run("tail -c 2500 /tmp/install.log")[1])
    vm.stop()
    raise

vm = VM(out / "vm2", *UEFI, forward={8021: 9999})
try:
    vm.wait_for_agent()
    code, text = vm.run("for i in $(seq 40); do pgrep -f [s]ddm-greeter && exit 0; sleep 2; done; systemctl status sddm", timeout=100)
    check("the installed system reaches the login screen", code == 0, text)
    time.sleep(6)
    subprocess.run(["import", "-window", "root", str(out / "installed-login.png")], check=False)
    vm.type("wrong")
    vm.key("ret")
    time.sleep(6)
    code, text = vm.run("pgrep -u asha -x 'labwc|Hyprland'")
    check("the login screen refuses a wrong password", code != 0, text)
    vm.type("secret")
    vm.key("ret")
    code, text = vm.run("for i in $(seq 30); do pgrep -u asha -x 'labwc|Hyprland' && exit 0; sleep 2; done; journalctl -b -u sddm --no-pager | tail -20", timeout=90)
    check("typing the password starts the desktop", code == 0, text)
    time.sleep(12)
    subprocess.run(["import", "-window", "root", str(out / "installed-desktop.png")], check=False)
    code, text = vm.run("cat /home/asha/.local/state/myos/session.log; cat /var/lib/sddm/state.conf")
    check("MyOS was preselected, not plain Hyprland", "session: " in text, text)
    code, text = vm.run("for p in waybar qs swaync; do pgrep -u asha -f \"(^|/)$p( |$)\" >/dev/null || echo missing $p; done")
    check("bar, dock and notifications run", text == "", text)
    code, text = vm.run("pacman -Q myos-desktop myos-theme wine vulkan-swrast && ! grep -q '^\\[myos\\]' /etc/pacman.conf && pacman -Sy >/dev/null && echo fine; pacman-conf --repo-list | sort | uniq -d")
    check("packages are in place and pacman still works", text.endswith("fine"), text)
    code, text = vm.run("systemctl --failed --no-legend")
    check("no failed services", text == "", text)

    # Security: nothing of the live system is left, and the network stays out.
    # The guest agent logs its commands, so the password hash itself stays out of them.
    find = "h=$(getent shadow asha | cut -d: -f2); "
    code, text = vm.run(find + 'grep -cF "$h" /etc/shadow')
    check("the search for saved passwords can find one", text == "2", text)  # root and asha
    code, text = vm.run(find + "getent passwd live; ls /etc/sddm.conf.d 2>/dev/null; grep -rsn 'NOPASSWD\\|!authenticate' /etc/sudoers /etc/sudoers.d | grep -v ':[0-9]*:[[:space:]]*#'; "
                        "awk -F: '$2 == \"\" {print \"no password: \" $1}' /etc/shadow; ls /etc/ssh/ssh_host_* 2>/dev/null; "
                        'grep -rlsF "$h" /etc /var /home /root /usr/share | grep -v "^/etc/shadow-*$"; journalctl --no-pager | grep -F "$h" | cut -c1-200')
    check("no live user, automatic login, passwordless account or saved password", text == "", text)
    code, text = vm.run("runuser -l asha -c 'sudo -n true'")
    check("sudo asks for the password", code != 0, text)
    code, text = vm.run("stat -c '%a %n' /home/asha; find / -xdev \\( -type f -o -type d ! -perm -1000 \\) -perm -0002 2>/dev/null | head")
    check("private home folder, nothing writable by everyone", text == "700 /home/asha", text)
    print("     setuid programs:", vm.run("find / -xdev -type f -perm -4000 -printf '%f '")[1])
    print("     listening:", vm.run("ss -tulnpH")[1])
    code, text = vm.run("ufw status verbose")
    check("the firewall is on", "Status: active" in text and "deny (incoming)" in text, text)
    vm.run("cd /var/empty && systemd-run --unit=web --collect python3 -m http.server 9999 && sleep 2")
    check("it blocks a connection from outside", not reachable(8021))
    vm.run("ufw allow 9999/tcp")
    check("and lets it through once allowed", reachable(8021))
    vm.run("ufw delete allow 9999/tcp; systemctl stop web")
    # Setting up a machine that is reached over SSH must not lock its owner out.
    code, text = vm.run("pacman -S --noconfirm --needed openssh >/dev/null 2>&1; systemctl enable --now sshd; systemctl disable ufw; ufw disable; "
                        "myos-setup --no-drivers asha; systemctl is-enabled ufw; grep ^ENABLED /etc/ufw/ufw.conf; ufw show added", timeout=300)
    check("the firewall keeps SSH open where it is in use", "allow 22/tcp" in text and "ENABLED=yes" in text, text)
finally:
    vm.stop()

print(f"\n{len(failures)} failure(s)" + (": " + ", ".join(failures) if failures else ""))
sys.exit(bool(failures))
