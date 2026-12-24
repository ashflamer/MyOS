#!/usr/bin/env bash
# Turns an Arch Linux installation into MyOS.
#   ./install.sh [--no-compat] [--security] [--no-drivers]
#
#   --no-compat    skip Wine, Flatpak, containers and gaming tools
#   --security     add the Parrot-style security tools
#   --no-drivers   leave the graphics drivers alone
set -euo pipefail
cd "$(dirname "$0")"

compat=1 security=0 setup=()
for arg; do
    case $arg in
        --no-compat) compat=0 ;;
        --security) security=1 ;;
        --no-drivers) setup+=(--no-drivers) ;;
        *) sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 2 ;;
    esac
done
step() { printf '\n\e[1;34m==> %s\e[0m\n' "$*"; }

command -v pacman >/dev/null || { echo "MyOS needs Arch Linux or a distribution based on it." >&2; exit 1; }
(( EUID != 0 )) || { echo "Run it as your normal user; it asks for sudo when needed." >&2; exit 1; }
sudo -v

step "1/5  Enabling the multilib repository"
if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
fi

step "2/5  Installing packages"
lists=(packages/base.txt packages/desktop.txt)
(( compat )) && lists+=(packages/compat.txt)
(( security )) && lists+=(packages/security.txt)
mapfile -t names < <(sed 's/#.*//; /^\s*$/d' "${lists[@]}")
sudo pacman -Syu --needed --noconfirm "${names[@]}"

step "3/5  Building the MyOS packages"
pkg/build.sh out/repo
sudo pacman -U --noconfirm out/repo/*.pkg.tar.zst

step "4/5  Drivers, services and settings"
sudo myos-setup "${setup[@]}" "$USER"

step "5/5  Matching the effects to your GPU"
echo "Graphics tier: $(myos-tier auto)   (change it any time with Super+G)"

printf '\nDone. Restart, then pick "MyOS" on the login screen.\n'
