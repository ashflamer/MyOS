#!/usr/bin/env bash
# Runs inside archlinux:latest as root: builds the packages, then the ISO.
set -euo pipefail
printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> /etc/pacman.conf
pacman -Syu --noconfirm --needed base-devel git jq archiso \
    meson ninja wayland-protocols wayland libglvnd mpv gtk-update-icon-cache
useradd -m builder
mkdir -p out && chown builder out
runuser -u builder -- pkg/build.sh out/repo
# Mirrors drop a download now and then. What did arrive stays in pacman's cache.
for try in 1 2 3; do
    iso/build.sh out/repo out && break
    (( try < 3 )) || exit 1
    sleep 20
done
chmod -R a+rX out
