#!/usr/bin/env bash
# Starts every tool of packages/security.txt once. Run it on Arch with those installed.
set -uo pipefail
failed=()
while read -r package command; do
    [[ -n $package ]] || continue
    # In a login shell, whose PATH is the one of the desktop (exiftool needs it).
    out=$(timeout 120 bash -lc "$command" 2>&1 </dev/null)
    code=$?
    # Many print their help with an exit code of 1, 2 or 255, which is fine.
    if (( code >= 124 && code != 255 )) || grep -qE 'error while loading shared|Traceback|cannot load such file|command not found' <<<"$out"; then
        failed+=("$package ($code): $(tail -4 <<<"$out" | cut -c1-200 | tr '\n' ' ')")
    else
        echo "ok   $package: $(grep -m1 '[0-9]' <<<"$out" | cut -c1-90)"
    fi
done <<'LIST'
nmap nmap --version
wireshark-qt env QT_QPA_PLATFORM=offscreen wireshark --version
tcpdump tcpdump --version
aircrack-ng aircrack-ng --help
hashcat hashcat --version
john john --list=build-info
hydra hydra -h
sqlmap sqlmap --version
metasploit msfconsole --version
nikto nikto -Version
masscan masscan --version
ettercap ettercap --version
radare2 r2 -v
ghidra ghidra-analyzeHeadless
gobuster gobuster --version
binwalk binwalk --version
perl-image-exiftool exiftool -ver
tor tor --version
torsocks torsocks --version
torbrowser-launcher torbrowser-launcher --help
proxychains-ng proxychains4 true
wireguard-tools wg --version
openvpn openvpn --version
networkmanager-openvpn ls /usr/lib/NetworkManager/VPN/nm-openvpn-service.name
keepassxc env QT_QPA_PLATFORM=offscreen keepassxc-cli --version
mat2 mat2 --version
macchanger macchanger --version
firejail firejail --version
apparmor apparmor_parser --version
LIST
(( ${#failed[@]} == 0 )) || { printf '::error::%s\n' "${failed[@]}"; exit 1; }
