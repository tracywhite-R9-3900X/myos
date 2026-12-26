#!/usr/bin/env bash
# Installs the OS from the real installer file onto an empty virtual PC, then starts it.
# Usage: install-test.sh modern|old-pc INSTALLER.iso SSH_KEY
# Only the answers a person would click are filled in automatically. The rest is the shipped installer.
set -uo pipefail

mode=$1 iso=$(realpath "$2") key=$3
case "$mode" in modern) n=1 ;; old-pc) n=2 ;; *) echo "unknown mode $mode" >&2; exit 2 ;; esac
port=$((2240 + n)) web=$((8240 + n))
out=results/install-$mode; mkdir -p "$out/web" "$out/iso"
report="$out/report.md"; failures=0; : >"$report"

note() { printf '| %s | %s |\n' "$1" "$2" | tee -a "$report"; }
check() {
    local name=$1; shift
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"; else note "$name" "❌ FAIL"; failures=$((failures + 1)); fi
}
vm() {
    timeout 60 ssh -i "$key" -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 -o LogLevel=ERROR tester@127.0.0.1 "$@"
}
wait_for() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || return 1; sleep 3; done; }

xorriso -osirrox on -indev "$iso" -extract /images/pxeboot "$out/iso/boot" -extract /osbuild.ks "$out/iso/osbuild.ks" >>"$out/log.txt" 2>&1
chmod -R u+w "$out/iso"
label=$(blkid -o value -s LABEL "$iso")
{
    cat "$out/iso/osbuild.ks"
    cat <<KS

text
lang en_US.UTF-8
keyboard --xlayouts='pt'
timezone Europe/Lisbon --utc
network --bootproto=dhcp
zerombr
clearpart --all --initlabel
autopart --type=btrfs --noswap
rootpw --lock
user --name=tester --password=tester --plaintext --groups=wheel
sshkey --username=tester "$(cat "$key.pub")"
bootloader --append="systemd.wants=sshd.service console=tty0 console=ttyS0"
poweroff
KS
} >"$out/web/test.ks"

firmware=()
if [[ "$mode" == modern ]]; then
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
    firmware=(-drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"
        -drive "if=pflash,format=raw,file=$out/vars.fd")
fi
qemu-img create -q -f qcow2 "$out/disk.qcow2" 40G
python3 -m http.server "$web" --bind 127.0.0.1 --directory "$out/web" >>"$out/log.txt" 2>&1 & server=$!
qemu=
trap 'kill $server $qemu 2>/dev/null; rm -rf "$out/disk.qcow2" "$out/vars.fd" "$out/iso"' EXIT
machine=(-machine "q35,accel=kvm" -cpu host -smp 2 -m 4096 "${firmware[@]}" -display none
    -drive "file=$out/disk.qcow2,if=virtio,format=qcow2")

echo "Installing. This takes several minutes."
timeout 1800 qemu-system-x86_64 "${machine[@]}" -no-reboot -cdrom "$iso" \
    -kernel "$out/iso/boot/vmlinuz" -initrd "$out/iso/boot/initrd.img" \
    -append "inst.stage2=hd:LABEL=$label inst.ks=http://10.0.2.2:$web/test.ks inst.text console=ttyS0" \
    -nic user,model=virtio-net-pci -serial file:"$out/install.log" >"$out/qemu.log" 2>&1
check "Installer finishes ($mode)" grep -qaE "reboot: Power down|Powering off|Power down" "$out/install.log"

qemu-system-x86_64 "${machine[@]}" -device virtio-vga \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$port"-:22 \
    -serial file:"$out/start.log" >>"$out/qemu.log" 2>&1 & qemu=$!
check "Installed PC starts ($mode)" wait_for 240 vm true
if [[ "$mode" == old-pc ]]; then
    check "It really used BIOS mode" vm "test ! -d /sys/firmware/efi"
else
    check "It really used UEFI mode" vm "test -d /sys/firmware/efi"
fi
check "Keyboard chosen in the installer is kept ($mode)" vm "localectl | grep -q 'X11 Layout: pt'"
check "The PC has our name, not Fedora's ($mode)" vm '. /etc/os-release; echo "$(uname -n), expected $DEFAULT_HOSTNAME"; [ "$(uname -n)" = "$DEFAULT_HOSTNAME" ]'
check "Our desktop settings are in the new home ($mode)" vm "grep -q /usr/share/myos ~/.config/niri/config.kdl && test -f ~/.config/dms/settings.json"
check "Updates will come from our project ($mode)" vm "echo tester | sudo -S bootc status --json | jq -e '.spec.image.image | startswith(\"ghcr.io/\")'"
vm "echo tester | sudo -S bootc status; lsblk -f; localectl; systemctl --failed --no-pager" >"$out/system.txt" 2>&1
exit $((failures > 0))
