#!/usr/bin/env bash
# Builds the bootable MyOS ISO. Run as root on Arch Linux with archiso installed,
# after pkg/build.sh.
#   sudo iso/build.sh [REPO_DIR] [OUTPUT_DIR]     default: ./out/repo ./out
set -euo pipefail
(( EUID == 0 )) || { echo "Run it as root." >&2; exit 1; }
root=$(cd "$(dirname "$0")/.." && pwd)
repo=$(realpath "${1:-$root/out/repo}")
mkdir -p "${2:-$root/out}"
out=$(realpath "${2:-$root/out}")
[[ -f $repo/myos.db ]] || { echo "No package repository in $repo; run pkg/build.sh first." >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/var/tmp}/myos-iso.XXXX")
trap 'rm -rf "$work"' EXIT
profile=$work/profile
etc=$profile/airootfs/etc
names() { sed 's/#.*//; /^\s*$/d' "$@"; }

# Start from Arch's own install medium, then drop what a desktop does not need:
# networkd and iwd (NetworkManager does that job), cloud-init, netboot hooks.
cp -R /usr/share/archiso/configs/releng "$profile"
keep=$work/keep; mkdir "$keep"
mv "$etc"/systemd/system/{pacman-init.service,etc-pacman.d-gnupg.mount} "$keep"
rm -rf "$etc"/systemd/system "$etc"/systemd/network{,d.conf.d} "$etc"/systemd/resolved.conf.d \
    "$etc"/{resolv.conf,motd,ssh} "$profile"/airootfs/root "$profile"/airootfs/usr/local/bin
mkdir -p "$etc"/systemd/system
mv "$keep"/* "$etc"/systemd/system/
sed -i 's/ archiso_pxe_common archiso_pxe_nbd archiso_pxe_http archiso_pxe_nfs//; s/^COMPRESSION=.*/COMPRESSION="zstd"/; s/^COMPRESSION_OPTIONS=.*/COMPRESSION_OPTIONS=(-15)/' \
    "$etc"/mkinitcpio.conf.d/archiso.conf

# base-devel is for building packages, which nobody does on a live system.
{ names "$root"/iso/packages.txt "$root"/packages/{base,desktop}.txt | grep -vx base-devel; echo myos-desktop; } |
    sort -u > "$profile/packages.x86_64"

# The MyOS packages travel on the ISO, both for the live system and the installer.
add_repo() { printf '\n[myos]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$1"; }
sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' "$profile/pacman.conf"
grep -q '^\[multilib\]' "$profile/pacman.conf"
# Not the build machine's own /etc/pacman.conf: containers drop man pages there.
cp "$profile/pacman.conf" "$etc/pacman.conf"
add_repo "$repo" >> "$profile/pacman.conf"
add_repo /opt/myos/repo >> "$etc/pacman.conf"
mkdir -p "$profile"/airootfs/opt/myos/repo
cp "$repo"/myos.db "$repo"/*.pkg.tar.zst "$profile"/airootfs/opt/myos/repo/

cp -R "$root"/iso/airootfs/. "$profile"/airootfs/
chmod 755 "$profile"/airootfs/usr/local/bin/*

# Installer defaults. The rest is asked by myos-install.
mkdir -p "$profile"/airootfs/usr/share/myos
# The new system's keyring is not trusted yet, and myos-setup needs pacman.
# The repository on the ISO is gone after the reboot, so drop it.
# archinstall puts GRUB only where firmware looks when it knows no better. An entry of
# its own comes before what an earlier system left in the firmware's list.
# GRUB's menu also lists firmware BootNext chainload entries from an earlier system,
# and can end up defaulting to one of them; pin the default to the Arch Linux entry.
# shellcheck disable=SC2016
finish='pacman-key --init && pacman-key --populate archlinux
sed -i "/^\[myos\]/,/^Server/d" /etc/pacman.conf
[ ! -d /sys/firmware/efi/efivars ] || grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=MyOS || true
sed -i "s/^GRUB_DEFAULT=.*/GRUB_DEFAULT=0/; s/^GRUB_SAVEDEFAULT=.*/GRUB_SAVEDEFAULT=false/; s/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=0/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=hidden/" /etc/default/grub
grep -q "^GRUB_DEFAULT=" /etc/default/grub || echo "GRUB_DEFAULT=0" >> /etc/default/grub
grep -q "^GRUB_SAVEDEFAULT=" /etc/default/grub || echo "GRUB_SAVEDEFAULT=false" >> /etc/default/grub
grep -q "^GRUB_TIMEOUT=" /etc/default/grub || echo "GRUB_TIMEOUT=0" >> /etc/default/grub
grep -q "^GRUB_TIMEOUT_STYLE=" /etc/default/grub || echo "GRUB_TIMEOUT_STYLE=hidden" >> /etc/default/grub
grub-mkconfig -o /boot/grub/grub.cfg || true
myos-setup $(awk -F: "\$3 >= 1000 && \$3 < 60000 {print \$1}" /etc/passwd)'
names "$root"/packages/{base,desktop,compat}.txt | jq -R . | jq -s --arg finish "$finish" '{
    hostname: "myos",
    kernels: ["linux"],
    ntp: true,
    swap: {enabled: true, algorithm: "zstd"},
    bootloader_config: {bootloader: "Grub", uki: false, removable: true},
    network_config: {type: "nm"},
    mirror_config: {optional_repositories: ["multilib"]},
    pacman_config: {color: true, parallel_downloads: 5},
    packages: (. + ["myos-desktop"] | unique),
    custom_commands: [$finish]
}' > "$profile"/airootfs/usr/share/myos/install.json

enable() { # enable TARGET UNIT...
    local target=$1 unit; shift
    mkdir -p "$etc/systemd/system/$target.wants"
    for unit; do
        local dir=/usr/lib/systemd/system
        [[ -e $etc/systemd/system/$unit ]] && dir=/etc/systemd/system
        ln -sf "$dir/$unit" "$etc/systemd/system/$target.wants/$unit"
    done
}
enable multi-user.target NetworkManager.service pacman-init.service qemu-guest-agent.service vmtoolsd.service vboxservice.service
enable graphical.target power-profiles-daemon.service
enable bluetooth.target bluetooth.service
enable sysinit.target systemd-timesyncd.service
ln -sf /usr/lib/systemd/system/sddm.service "$etc"/systemd/system/display-manager.service
ln -sf /usr/lib/systemd/system/graphical.target "$etc"/systemd/system/default.target

# Boot menus: our name, a short wait, and a safe entry for awkward GPUs. The live
# system may keep up to half the RAM of new files (archiso's default is 256 MB).
loader=$profile/efiboot/loader
rm -f "$loader"/entries/*speech*
sed -i 's/^timeout.*/timeout 4/; s/^beep.*/beep off/' "$loader/loader.conf"
entry=$(ls "$loader"/entries/01-*linux.conf)
sed -i 's/^title.*/title    MyOS/; s/%KERNEL_PARAMS%/%KERNEL_PARAMS% cow_spacesize=50% quiet/' "$entry"
sed 's/^title.*/title    MyOS (safe graphics)/; s/^sort-key.*/sort-key 02/; s/ quiet$/ nomodeset/' "$entry" > "$loader/entries/02-myos-safe.conf"
cat > "$profile/syslinux/archiso_sys-linux.cfg" <<'CFG'
LABEL arch
MENU LABEL MyOS
LINUX /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
INITRD /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% cow_spacesize=50% quiet

LABEL safe
MENU LABEL MyOS (safe graphics)
LINUX /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux
INITRD /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux.img
APPEND archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% cow_spacesize=50% nomodeset
CFG
cp "$root/iso/splash.png" "$profile/syslinux/splash.png"
sed -i 's/^MENU TITLE.*/MENU TITLE MyOS/; s/^TIMEOUT.*/TIMEOUT 40/' "$profile"/syslinux/*.cfg

cat >> "$profile/profiledef.sh" <<'DEF'
iso_name="myos"
iso_label="MYOS_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="MyOS <https://github.com/ashflamer/MyOS>"
iso_application="MyOS live and install medium"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '19' '-b' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/live"]="0:0:440"
  ["/usr/local/bin/myos-install"]="0:0:755"
  ["/usr/local/bin/pacstrap"]="0:0:755"
)
DEF

mkarchiso -v -w "$work/build" -o "$out" "$profile"
