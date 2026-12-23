#!/usr/bin/env bash
# Checks which tier myos-tier picks for common machines, using a fake /sys.
set -uo pipefail
cd "$(dirname "$0")/.." || exit
failed=0
card() { # card N driver device boot_vga [vram]
    local d=$sys/class/drm/card$1/device
    mkdir -p "$d" "$sys/drivers/$2"
    echo 0xffff > "$d/vendor"; echo "$3" > "$d/device"; echo "$4" > "$d/boot_vga"
    ln -s "$sys/drivers/$2" "$d/driver"
    if [[ -n ${5:-} ]]; then echo "$5" > "$d/mem_info_vram_total"; fi
}
expect() { # expect TIER NAME
    local got; got=$(MYOS_SYSFS=$sys HOME=$sys bin/myos-tier detect)
    if [[ $got == "$1" ]]; then echo "ok   $2: $got"; else echo "FAIL $2: $got, expected $1"; failed=1; fi
    rm -rf "$sys"
}
new() { sys=$(mktemp -d); mkdir -p "$sys/class/drm"; }

new; expect potato "no graphics card"
new; card 0 i915 0x0116 1; expect potato "Sandy Bridge laptop (2011)"
new; card 0 i915 0x2a42 1; expect potato "Core 2 Duo laptop (2008)"
new; card 0 i915 0x0166 1; expect lite "Ivy Bridge laptop (2012)"
new; card 0 i915 0x0f31 1; expect lite "Bay Trail netbook"
new; card 0 i915 0x0a16 1; expect lite "Haswell laptop (2013)"
new; card 0 i915 0x1616 1; expect lite "Broadwell laptop (2015)"
new; card 0 i915 0x5916 1; expect balanced "Kaby Lake laptop (2017)"
new; card 0 i915 0x9a49 1; expect balanced "Tiger Lake laptop (2020)"
new; card 0 xe 0x64a0 1; expect balanced "Lunar Lake laptop (2024)"
new; card 0 amdgpu 0x1638 1 536870912; expect balanced "Ryzen laptop"
new; card 0 amdgpu 0x73df 1 12868124672; expect ultra "Radeon RX 6700 XT"
new; card 0 radeon 0x9832 1; expect lite "old AMD E-series"
new; card 0 nvidia 0x2684 1; expect ultra "GeForce RTX 4090"
new; card 0 nouveau 0x1c82 1; expect lite "GeForce GTX 1050 Ti on nouveau"
new; card 0 nvidia 0x2560 0; card 1 i915 0x46a6 1; expect balanced "hybrid laptop, Intel drives the screen"
new; card 0 virtio-pci 0x1050 1; expect potato "virtual machine"
exit $failed
