#!/usr/bin/env bash
# Starts the ISO on a PC whose graphics cannot show the desktop. It must say so, instead of staying black.
# Usage: no-3d-test.sh ISO KEY
set -uo pipefail
iso=$(realpath "$1") key=$2 port=2247 screen=:107 out=results/live-no-3d failures=0
mkdir -p "$out"; report=$out/report.md; : >"$report"
note() { printf '| %s (stick, no 3D) | %s |\n' "$1" "$2" | tee -a "$report"; }
check() { local name=$1; shift; echo "=== $name" >>"$out/log.txt"
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"; else note "$name" "❌ FAIL"; failures=$((failures + 1)); fi; }
root() { timeout 60 ssh -i "$key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR -p "$port" root@127.0.0.1 "$@"; }
wait_for() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || return 1; sleep 3; done; }
photo() { import -display "$screen" -window root "$out/$1.png" 2>/dev/null && convert "$out/$1.png" -trim +repage "$out/$1.png" 2>/dev/null; }
# What is written on the screen, in one long line, so a line break in the middle does not matter
says() { root '[ "$(cat /sys/class/tty/tty0/active)" = tty8 ] && tr -s " \n" " " </dev/vcs8' | tee /dev/stderr | grep -F "$1"; }

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
secret() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(base64 -w0)"; }
login=$(secret ssh.authorized_keys.root <"$key.pub")
start=$(printf '[Unit]\nWants=sshd.service\n' | secret systemd.unit-dropin.multi-user.target)
Xvfb "$screen" -screen 0 2080x1300x24 >/dev/null 2>&1 & xvfb=$!
sleep 2
DISPLAY=$screen qemu-system-x86_64 -machine q35,accel=kvm -smp 2 -m 5120 -cpu host \
    -drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd" -drive "if=pflash,format=raw,file=$out/vars.fd" \
    -smbios "$login" -smbios "$start" \
    -device qemu-xhci -drive file="$iso",if=none,id=stick,format=raw,snapshot=on -device usb-storage,drive=stick,removable=on,bootindex=1 \
    -device virtio-vga,xres=1280,yres=800 -display sdl \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$port"-:22 \
    -serial file:"$out/serial.log" >"$out/qemu.log" 2>&1 & qemu=$!
trap 'kill $qemu $xvfb 2>/dev/null' EXIT

if ! wait_for 300 root true; then photo stuck; note "Starts" "❌ FAIL"; tail -30 "$out/serial.log" "$out/qemu.log"; exit 1; fi
note "Starts" "✅ pass"
check "A virtual machine: explains which switch is missing" wait_for 150 says 'Switch on "3D acceleration"'
check "And that nothing was changed" says "Nothing was installed or changed."
sleep 3; photo virtual-machine
# The memory of the console can hold text that nobody sees. So measure the picture: several lines, not one.
visible() { local h; h=$(identify -format %h "$out/$1.png"); echo "$1: $h pixels high"; ((h > 100)); }
check "A virtual machine: that text is really on the screen" visible virtual-machine
# The same once more, while it takes itself for a real PC
root 'mount --bind /usr/bin/false /usr/bin/systemd-detect-virt; chvt 1; printf "\033c" >/dev/tty8; systemctl restart greetd.service; systemctl restart myos-check-picture.service' >>"$out/log.txt" 2>&1
check "A real PC: says that it will not work there" wait_for 150 says "will not work on this PC. Nothing was installed or changed."
sleep 3; photo real-pc
check "A real PC: that text is really on the screen" visible real-pc
root "journalctl -b -u greetd -u myos-check-picture --no-pager | tail -40; lspci" >"$out/no-3d.txt" 2>&1
exit $((failures > 0))
