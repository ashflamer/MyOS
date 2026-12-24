#!/usr/bin/env bash
# Builds the three MyOS packages and a pacman repository holding them.
#   pkg/build.sh [OUTPUT_DIR]      default: ./out/repo
set -euo pipefail
(( EUID != 0 )) || { echo "makepkg refuses to run as root; use a normal user." >&2; exit 1; }

MYOS_ROOT=$(cd "$(dirname "$0")/.." && pwd)
export MYOS_ROOT
mkdir -p "${1:-$MYOS_ROOT/out/repo}"
out=$(realpath "${1:-$MYOS_ROOT/out/repo}")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

version=1.0.$(git -c safe.directory="$MYOS_ROOT" -C "$MYOS_ROOT" rev-list --count HEAD 2>/dev/null || date +%Y%m%d)
rm -f "$out"/myos.{db,files}* "$out"/myos-desktop-*
for name in mpvpaper myos-theme myos-desktop; do
    cp -R "$MYOS_ROOT/pkg/$name" "$work/"
    sed -i "s/^pkgver=0$/pkgver=$version/" "$work/$name/PKGBUILD"
    # -d: myos-desktop needs its dependencies at run time, not to be packaged.
    flags=(-s); [[ $name == mpvpaper ]] || flags=(-d)
    (cd "$work/$name" && PKGDEST="$out" PKGEXT=.pkg.tar.zst makepkg --noconfirm --needed -f "${flags[@]}")
done
repo-add -q "$out/myos.db.tar.gz" "$out"/*.pkg.tar.zst
# Release assets cannot be symbolic links.
for f in db files; do rm -f "$out/myos.$f"; cp "$out/myos.$f.tar.gz" "$out/myos.$f"; done
ls -lh "$out"
