"""A QEMU virtual machine that can be driven from a test: run commands inside
through the guest agent, press keys, move the mouse, take screenshots."""
import base64
import json
import socket
import subprocess
import time
from pathlib import Path


class Socket:
    def __init__(self, path):
        self.path = str(path)
        self.sock = None

    def connect(self, timeout=30):
        end = time.time() + timeout
        while True:
            try:
                self.sock = socket.socket(socket.AF_UNIX)
                self.sock.connect(self.path)
                self.sock.settimeout(20)
                self.file = self.sock.makefile("r", encoding="utf-8", errors="replace")
                return
            except OSError:
                if time.time() > end:
                    raise
                time.sleep(0.3)

    def ask(self, command, **arguments):
        self.sock.sendall(json.dumps({"execute": command, "arguments": arguments}).encode() + b"\n")
        while True:
            reply = json.loads(self.file.readline())
            if "return" in reply:
                return reply["return"]
            if "error" in reply:
                raise RuntimeError(f"{command}: {reply['error'].get('desc')}")


class VM:
    WIDTH, HEIGHT = 1440, 900

    def __init__(self, folder, *extra, memory="6G", forward=None):
        """forward: {port on this machine: port in the guest}"""
        ports = "".join(f",hostfwd=tcp:127.0.0.1:{host}-:{guest}" for host, guest in (forward or {}).items())
        self.folder = Path(folder)
        self.folder.mkdir(parents=True, exist_ok=True)
        for name in ("qmp", "qga"):
            (self.folder / name).unlink(missing_ok=True)
        self.process = subprocess.Popen([
            "qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", memory, "-machine", "q35",
            "-device", f"virtio-vga-gl,xres={self.WIDTH},yres={self.HEIGHT}", "-display", "gtk,gl=on,show-menubar=off,zoom-to-fit=on",
            "-device", "qemu-xhci", "-device", "usb-tablet", "-device", "usb-kbd",
            "-nic", f"user,id=net,model=virtio-net-pci{ports}", "-audiodev", "none,id=a", "-device", "intel-hda", "-device", "hda-duplex,audiodev=a",
            "-serial", f"file:{self.folder}/serial.log",
            "-qmp", f"unix:{self.folder}/qmp,server=on,wait=off", "-device", "virtio-serial",
            "-chardev", f"socket,path={self.folder}/qga,server=on,wait=off,id=qga",
            "-device", "virtserialport,chardev=qga,name=org.qemu.guest_agent.0", *extra,
        ])
        self.qmp = Socket(self.folder / "qmp")
        self.qmp.connect()
        self.qmp.file.readline()
        self.qmp.ask("qmp_capabilities")
        # The guest's screen follows the size of QEMU's window.
        subprocess.run(["xdotool", "search", "--sync", "--onlyvisible", "--name", "QEMU",
                        "windowmove", "0", "0", "windowsize", str(self.WIDTH), str(self.HEIGHT)], timeout=30, check=False)

    def wait_for_agent(self, timeout=300):
        end = time.time() + timeout
        while time.time() < end:
            self.qga = Socket(self.folder / "qga")
            self.qga.connect()
            self.qga.sock.settimeout(4)
            try:
                self.qga.ask("guest-ping")
                self.qga.sock.settimeout(60)
                return
            except (OSError, ValueError):
                self.qga.sock.close()
                time.sleep(2)
        raise TimeoutError("the guest agent never answered; did the system boot?")

    def run(self, script, user=None, timeout=60):
        """Runs a shell script in the guest; returns (exit code, output)."""
        if user:
            head = 'export XDG_RUNTIME_DIR=/run/user/$(id -u); export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus; ' \
                   'export WAYLAND_DISPLAY=$(cd $XDG_RUNTIME_DIR; ls -t | grep -E "^wayland-[0-9]+$" | head -1); ' \
                   'export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t $XDG_RUNTIME_DIR/hypr 2>/dev/null | head -1); ' \
                   '[ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] || unset HYPRLAND_INSTANCE_SIGNATURE; cd; '
            path, argv = "/usr/bin/runuser", ["-l", user, "-c", head + script]
        else:
            path, argv = "/usr/bin/bash", ["-lc", script]
        pid = self.qga.ask("guest-exec", path=path, arg=argv, **{"capture-output": True})["pid"]
        end = time.time() + timeout
        while time.time() < end:
            status = self.qga.ask("guest-exec-status", pid=pid)
            if status["exited"]:
                text = b"".join(base64.b64decode(status.get(k, "")) for k in ("out-data", "err-data"))
                return status.get("exitcode", -1), text.decode(errors="replace").strip()
            time.sleep(0.2)
        return -1, "timed out"

    def fetch(self, path, target):
        handle = self.qga.ask("guest-file-open", path=path, mode="r")
        with open(target, "wb") as f:
            while True:
                part = self.qga.ask("guest-file-read", handle=handle, count=1 << 20)
                f.write(base64.b64decode(part["buf-b64"]))
                if part["eof"]:
                    break
        self.qga.ask("guest-file-close", handle=handle)

    def key(self, combo, hold=0.05):
        keys = combo.split("+")
        self.press(*keys)
        time.sleep(hold)
        self.release(*reversed(keys))

    def _keys(self, keys, down):
        self.qmp.ask("input-send-event", events=[
            {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": k}}} for k in keys])

    def press(self, *keys):
        self._keys(keys, True)

    def release(self, *keys):
        self._keys(keys, False)

    PLAIN = dict(zip(" .-/,;'=[]\\`", "spc dot minus slash comma semicolon apostrophe equal bracket_left bracket_right backslash grave_accent".split()))
    SHIFTED = dict(zip('!@#$%^&*()_+{}|:"<>?~', "1234567890-=[]\\;',./`"))

    def type(self, text):
        """Presses the keys of a US keyboard."""
        for ch in text:
            low = self.SHIFTED.get(ch, ch.lower())
            code = self.PLAIN.get(low, low)
            self.key(code if low == ch else f"shift+{code}", 0.02)
            time.sleep(0.02)

    def link(self, up):
        """Plugs the network in or out."""
        self.qmp.ask("set_link", name="net", up=up)

    def plug_in_stick(self, folder):
        """Plugs in a USB stick that holds the files of a folder on this machine."""
        self.qmp.ask("blockdev-add", driver="vvfat", dir=str(Path(folder).resolve()), **{"node-name": "stick", "read-only": True})
        self.qmp.ask("device_add", driver="usb-storage", drive="stick", id="usbstick", removable=True)

    def wait_until_off(self, timeout=120):
        """Waits for the machine to stop. Returns "guest-reset" for a restart, "guest-shutdown" for a shutdown."""
        self.qmp.sock.settimeout(timeout)
        reason = None
        while line := self.qmp.file.readline():
            event = json.loads(line)
            if event.get("event") == "SHUTDOWN":
                reason = event["data"]["reason"]
        self.process.wait(20)
        return reason

    def mouse(self, x, y):
        """Moves to a position given as fractions of the screen."""
        self.qmp.ask("input-send-event", events=[
            {"type": "abs", "data": {"axis": a, "value": int(v * 32767)}} for a, v in (("x", x), ("y", y))])

    def click(self, x, y, button="left"):
        self.mouse(x, y)
        time.sleep(0.15)
        for down in (True, False):
            self.qmp.ask("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": button}}])
            time.sleep(0.05)

    def stop(self):
        try:
            self.qmp.ask("quit")
        except (OSError, ValueError):
            pass
        try:
            self.process.wait(10)
        except subprocess.TimeoutExpired:
            self.process.kill()
