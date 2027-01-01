# MyOS

A dark, glassy, macOS-like Linux built on Arch. Windows glide on springs and
wobble when you drag them, panels are frosted glass, and `Super+Tab` opens a 3D
cover flow of your windows. On a machine without a usable GPU it falls back to a
light session that looks the same and skips the effects.

![Desktop](docs/images/desktop.jpg)

| | |
|---|---|
| ![3D window switcher](docs/images/switcher.jpg) | ![Spotlight](docs/images/spotlight.jpg) |
| ![Launchpad](docs/images/launchpad.jpg) | ![Login screen](docs/images/login.jpg) |

## Install

### On a new computer: the ISO

1. Download the ISO: open the latest run of the
   [ISO workflow](../../actions/workflows/iso.yml) and take the `myos-iso`
   artifact (GitHub asks you to sign in for this), or
   [build it yourself](#build-it-yourself).
2. Compare its checksum with the *SHA-256* line in the summary of that run:
   `sha256sum myos-*.iso`.
3. Write it to a USB stick (this erases the stick):
   `sudo dd if=myos-*.iso of=/dev/sdX bs=4M status=progress oflag=sync`,
   or use Ventoy, Rufus or balenaEtcher.
4. Turn off Secure Boot and start from the stick. You land on the live desktop.
   If the screen stays black, restart and pick **MyOS (safe graphics)**.
5. Try the live desktop first: Wi-Fi, sound, touchpad and brightness keys. What works
   there works after installing.
6. Click the network icon in the top bar to join your Wi-Fi, then **Install MyOS** in
   the dock. It asks for a disk, a user name, a password and your country. **It erases
   the whole disk**, but only after you type `yes`.
7. Restart, pull out the stick and log in. The session, shown at the bottom left,
   should say **MyOS**.

> **Live desktop warning:** the live session needs no password (it logs in as
> `live` with passwordless `sudo`) so that anyone at the keyboard has full
> control. That is by design for trying and installing — never leave a booted
> live USB unattended, and don't boot it on shared machines. Installing
> removes it completely: the installed system has no `live` user, no
> auto-login, and `sudo` asks for your password.

For another disk layout, disk encryption or another language, open a terminal and run
`myos-install --menus` instead. It opens the menus of archinstall.

### On an existing Arch installation

```sh
git clone https://github.com/ashflamer/MyOS.git
cd MyOS
./install.sh
```

The script goes through these steps in order:

1. Enables the `multilib` repository (32-bit Wine and games need it).
2. Installs the packages from [`packages/`](packages).
3. Builds and installs `mpvpaper`, `myos-theme` and `myos-desktop` from [`pkg/`](pkg).
4. Runs `myos-setup`: GPU drivers, services (SDDM, NetworkManager, Bluetooth), the
   firewall, and your settings. Existing settings move to `~/.config-before-myos-DATE`.
5. Runs `myos-tier auto` to match the effects to your GPU.

Options: `--no-compat` skips Wine, Flatpak and gaming tools; `--security` adds the
Parrot-style tools; `--no-drivers` leaves graphics drivers alone.

### Updating

Open **System Update** from Spotlight now and then. It updates everything that comes
from Arch (`sudo pacman -Syu`) and the apps from the store. For a newer MyOS itself,
run `git pull && ./install.sh` in a clone of this repository. That also works after
installing from the ISO.

## What makes up each part

Everything comes from the official Arch repositories except the rows marked
*built here*, which `pkg/build.sh` compiles from pinned, checksummed sources. You
do not need an AUR helper.

| Part | Package | Settings |
|---|---|---|
| Windows, animations, blur, shadows | `hyprland` | [`config/hypr/`](config/hypr) |
| Light session for weak GPUs | `labwc` | [`config/labwc/`](config/labwc) |
| Dock, desktop clock, 3D switcher | `quickshell` | [`shell/`](shell), `~/.config/myos/shell.json` |
| Menu bar | `waybar` | [`config/waybar/`](config/waybar) |
| Spotlight and Launchpad | `rofi` | [`config/rofi/`](config/rofi) |
| Control centre, notifications | `swaync` | [`config/swaync/`](config/swaync) |
| Live wallpaper | `mpvpaper` (*built here*, AUR-only) | `myos-wallpaper` |
| Still wallpaper | `awww` (the successor of `swww`) | `myos-wallpaper` |
| Wallpaper Engine scenes, optional | `linux-wallpaperengine-git` (AUR) | `myos-wallpaper set FOLDER` |
| GTK, icon, cursor and Qt themes | `myos-theme` (*built here*: WhiteSur), `kvantum`, `qt6ct` | [`pkg/myos-theme`](pkg/myos-theme/PKGBUILD) |
| Fonts | `inter-font`, `ttf-jetbrains-mono-nerd` | [`system/fonts.conf`](system/fonts.conf) |
| Login screen | `sddm` | [`sddm/myos/`](sddm/myos) |
| Lock screen, idle | `hyprlock`, `hypridle`, `swayidle` | [`config/hypr/`](config/hypr) |
| Terminal, files, browser, photos | `kitty`, `thunar`, `firefox`, `loupe` | [`config/kitty/`](config/kitty), [`system/mimeapps.list`](system/mimeapps.list) |
| App store | `gnome-software` with Flathub | |

SF Pro is not included because Apple's licence does not allow it. Apps that ask for
it get Inter, which is very close.

Hyprland 0.57 no longer reads `hyprland.conf`. Its settings are now Lua, so older
guides on the web do not apply.

## Shortcuts

`Super` is the Windows key. `Super+/` shows the full list on screen.

| Keys | Action |
|---|---|
| `Super+Space` | Spotlight |
| `Super+A` | Launchpad |
| `Super+Tab`, `Alt+Tab` | 3D window switcher |
| `Super+Return` / `E` / `B` | Terminal / files / browser |
| `Super+Q` / `M` / `F` | Close / minimise / full screen |
| `Super+T` | Float or tile the window |
| `Super+1` to `0` | Go to workspace; add `Shift` to take the window along |
| `Super+W` | Choose wallpaper |
| `Super+G` | Graphics quality |
| `Super+N` | Control centre |
| `Super+V` | Clipboard history |
| `Super+L` / `Escape` | Lock / power menu |
| `Print` | Screenshot an area |

## Make it yours

- **Hyprland:** put your changes in `~/.config/hypr/user.lua`. It loads last and
  survives updates.
- **Keyboard layout:** it starts as US English. For another one, set `kb_layout` in
  `user.lua` (it holds an example), or `XKB_DEFAULT_LAYOUT=de` in
  `~/.config/labwc/environment` for the light session. For the login screen, run
  `sudo localectl set-x11-keymap de`.
- **Dock and clock:** edit `~/.config/myos/shell.json`; it applies when you save.
  Right-click a dock icon to pin or unpin it. Set `"autohide": false` to keep the
  dock visible.
- **Wallpapers:** put images and videos in `~/Pictures/Wallpapers` and press
  `Super+W`. Shrink heavy videos first with `myos-wallpaper optimize FILE`.

## Run almost anything

| You want | Use |
|---|---|
| Windows programs | Double-click the `.exe` (Wine), or `winetricks` for extras |
| Apps such as Spotify, VLC or LibreOffice | **Software** in the dock (Flathub), or `flatpak install flathub APP` |
| `.deb` packages and Debian tools | `distrobox create -i debian` |
| Parrot OS tools | `myos-parrot tools` (from Arch) or `myos-parrot box` (Parrot's own container) |
| AppImages | Make the file executable and run it |
| Games | Steam from Flathub or `pacman -S steam`; `gamemode` and `gamescope` are included |

## Security

What is set up for you:

- **Firewall:** `ufw` refuses incoming connections. Open a port with
  `sudo ufw allow PORT`, or turn it off with `sudo ufw disable`; updates keep your
  choice. SSH stays open if it was already in use when MyOS was installed.
- **Lock screen:** `Super+L`, after 6 minutes without input, and always before the
  computer sleeps. If the lock screen crashes, the desktop stays covered and it
  starts again.
- **Software:** Arch packages are signed and `pacman` checks that. The three packages
  marked *built here* are not signed; their downloads are checked against SHA-256
  sums in this repository.

What to know:

- The disk is not encrypted unless you ask for it: install with `myos-install --menus`
  and choose *Disk encryption* under *Disk configuration*. Without it, someone who
  takes the laptop can read your files.
- Secure Boot has to stay off.
- Clipboard history is kept on disk in your home folder, unencrypted. Password
  managers that mark what they copy (KeePassXC does) are left out. Clear it with
  `cliphist wipe`.
- `myos-parrot box`, Wine and distrobox are for compatibility. They do not isolate:
  programs in them can read your files.
- AppArmor and Firejail come with the security tools but do nothing until you set
  them up.
- **Bluetooth and printing** are switched on at install so headsets, keyboards and
  printers just work. Bluetooth is not discoverable by default, and CUPS only
  listens when a print job wakes it (socket activation). Turn either off with
  `sudo systemctl disable --now bluetooth.service` or
  `sudo systemctl disable --now cups.socket`.

## Weak or no GPU

See [docs/performance.md](docs/performance.md) for what each tier turns off and
what else to try.

## Build it yourself

On Arch, with `archiso` and `base-devel` installed:

```sh
pkg/build.sh            # packages, into out/repo
sudo iso/build.sh       # the ISO, into out/
```

CI does the same on every push. It then boots the ISO in virtual machines and uses the
desktop with real key presses and mouse moves ([`tests/live.py`](tests/live.py)). Two of
them hold another Linux first: the test replaces it through the installer's questions,
logs in and does everyday things ([`tests/install.py`](tests/install.py)). It
also runs `install.sh` on a plain Arch, and starts every tool of `myos-parrot`
([`tests/tools.sh`](tests/tools.sh)) when that list changes.

## Credits

[Hyprland](https://hypr.land), [Quickshell](https://quickshell.org),
[WhiteSur](https://github.com/vinceliuice) by vinceliuice, and
[mpvpaper](https://github.com/GhostNaN/mpvpaper). The default wallpaper is original
and made by [`wallpapers/render.py`](wallpapers/render.py).
