#!/usr/bin/env bash
# Starts the USB stick image from a virtual USB port and checks that the login screen appears.
# Usage: stick-test.sh modern|old-pc DISK.raw
# The stick has no way in for a test, so this measures how colourful the screen is. Our purple login
# screen scores about 205, a full screen of start-up text at most 53, black 0. The picture is printed
# in the log so a person can look at it too.
set -uo pipefail
pc=$1 disk=$(realpath "$2")
case "$pc" in modern) screen=:97 ;; old-pc) screen=:98 ;; *) echo "modern or old-pc?" >&2; exit 2 ;; esac
out=results/stick-$pc; mkdir -p "$out"

qemu-img create -q -f qcow2 -F raw -b "$disk" "$out/disk.qcow2"
if [[ "$pc" == modern ]]; then
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
    machine=(-cpu host
        -drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"
        -drive "if=pflash,format=raw,file=$out/vars.fd")
else
    machine=(-cpu Nehalem)
fi
Xvfb "$screen" -screen 0 2080x1300x24 >/dev/null 2>&1 & xvfb=$!
sleep 2
DISPLAY=$screen qemu-system-x86_64 -machine q35,accel=kvm -smp 2 -m 4096 "${machine[@]}" \
    -device qemu-xhci -drive file="$out/disk.qcow2",if=none,id=stick,format=qcow2 \
    -device usb-storage,drive=stick,removable=on,bootindex=1 \
    -device virtio-vga-gl,xres=1280,yres=800 -display sdl,gl=on \
    -nic user,model=virtio-net-pci >"$out/qemu.log" 2>&1 & qemu=$!
trap 'kill $qemu $xvfb 2>/dev/null; rm -f "$out/disk.qcow2" "$out/vars.fd"' EXIT

colour() {
    convert "$1" -trim +repage -resize 400x -depth 8 -colorspace RGB \
        -fx 'max(r,max(g,b))-min(r,min(g,b))' -format '%[fx:int(10000*mean)]' info: 2>/dev/null || echo 0
}
score=0
for _ in $(seq 40); do
    sleep 6
    import -display "$screen" -window root "$out/screen.png" 2>/dev/null || continue
    score=$(colour "$out/screen.png")
    ((score > 120)) && break
done
sleep 5; import -display "$screen" -window root "$out/screen.png"
echo "::group::picture $out/screen.png"
convert "$out/screen.png" -trim +repage -resize 1000x -quality 55 jpg:- | base64 -w 4000
echo "::endgroup::"
if ((score > 120)); then echo "| Stick starts ($pc) | ✅ pass |"; else
    echo "| Stick starts ($pc) | ❌ FAIL, colour score $score |"; tail -20 "$out/qemu.log"; exit 1; fi
