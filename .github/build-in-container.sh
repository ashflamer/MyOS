#!/usr/bin/env bash
# Runs inside archlinux:latest as root: builds the packages, then the ISO.
set -euo pipefail
printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> /etc/pacman.conf
# Spare mirrors, for when the first one is stuck on a file.
# shellcheck disable=SC2016
printf 'Server = https://%s/$repo/os/$arch\n' geo.mirror.pkgbuild.com mirrors.kernel.org/archlinux \
    mirror.rackspace.com/archlinux mirrors.edge.kernel.org/archlinux >> /etc/pacman.d/mirrorlist
pacman -Syu --noconfirm --needed base-devel git jq archiso \
    meson ninja wayland-protocols wayland libglvnd mpv gtk-update-icon-cache
useradd -m builder
mkdir -p out && chown builder out
runuser -u builder -- pkg/build.sh out/repo
# What did arrive stays in pacman's cache, so another try is cheap.
for try in 1 2 3; do
    iso/build.sh out/repo out && break
    (( try < 3 )) || exit 1
    sleep 20
done
chmod -R a+rX out
