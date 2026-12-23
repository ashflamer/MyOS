#!/usr/bin/env bash
# Runs inside archlinux:latest as root: builds the packages, then the ISO.
set -euo pipefail
printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> /etc/pacman.conf
pacman -Syu --noconfirm --needed base-devel git jq archiso \
    meson ninja wayland-protocols wayland libglvnd mpv gtk-update-icon-cache
useradd -m builder
mkdir -p out && chown builder out
runuser -u builder -- pkg/build.sh out/repo
iso/build.sh out/repo out
chmod -R a+rX out
