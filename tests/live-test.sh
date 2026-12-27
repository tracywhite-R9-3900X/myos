#!/usr/bin/env bash
# Starts the live ISO the way a person would, and checks the desktop. Usage: live-test.sh WAY ISO KEY
#   ventoy-modern  from a Ventoy stick on a modern PC      ventoy-old-pc  the same on an old BIOS PC
#   stick-modern   written straight to a stick
# Also proves that the PC's own drive is not changed. Needs KVM, qemu, xvfb, imagemagick, and for
# Ventoy also VENTOY=folder of the unpacked Ventoy download.
set -uo pipefail
way=$1 iso=$(realpath "$2") key=$3
case "$way" in ventoy-modern) n=1 ;; ventoy-old-pc) n=2 ;; stick-modern) n=3 ;; *) echo "unknown way: $way" >&2; exit 2 ;; esac
port=$((2240 + n)) screen=:$((100 + n)) out=results/live-$way failures=0
mkdir -p "$out"; report=$out/report.md; : >"$report"

note() { printf '| %s (%s) | %s |\n' "$1" "$way" "$2" | tee -a "$report"; }
check() { local name=$1; shift; echo "=== $name" >>"$out/log.txt"
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"; else note "$name" "❌ FAIL"; failures=$((failures + 1)); fi; }
root() { timeout 60 ssh -i "$key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR -p "$port" root@127.0.0.1 "$@"; }
user() { root "systemctl --user -M live@ $*"; }
wait_for() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || return 1; sleep 3; done; }
photo() { import -display "$screen" -window root "$out/$1.png" 2>/dev/null && convert "$out/$1.png" -trim +repage "$out/$1.png" 2>/dev/null; }

# --- The stick
stick=$out/stick.raw
if [[ "$way" == ventoy-* ]]; then
    truncate -s 12G "$stick"
    loop=$(sudo losetup -fP --show "$(realpath "$stick")")
    (cd "$VENTOY" && printf 'y\ny\n' | sudo sh Ventoy2Disk.sh -I "$loop") >"$out/ventoy.log" 2>&1 || { tail -20 "$out/ventoy.log"; exit 1; }
    sudo partprobe "$loop"; sleep 2; mkdir -p "$out/mnt"
    sudo mount "${loop}p1" "$out/mnt" || sudo mount.exfat-fuse "${loop}p1" "$out/mnt" || exit 1
    sudo cp "$iso" "$out/mnt/myos-live.iso"; sudo mkdir -p "$out/mnt/ventoy"
    # The person picks the ISO in Ventoy's menu. This picks it after 3 seconds instead.
    printf '%s' '{"control":[{"VTOY_MENU_TIMEOUT":"3"},{"VTOY_DEFAULT_IMAGE":"/myos-live.iso"},{"VTOY_SECONDARY_BOOT_MENU":"0"}]}' |
        sudo tee "$out/mnt/ventoy/ventoy.json" >/dev/null
    sudo umount "$out/mnt"; sudo losetup -d "$loop"
else
    stick=$iso
fi
# --- The PC's own drive, with something on it
truncate -s 1G "$out/own-drive.raw"
mkfs.ext4 -q -L MY-FILES "$out/own-drive.raw"
before=$(sha256sum <"$out/own-drive.raw")

machine=(-cpu Nehalem)
if [[ "$way" != *old-pc ]]; then
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
    machine=(-cpu host -drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"
        -drive "if=pflash,format=raw,file=$out/vars.fd")
fi
# The ISO has no remote login. The virtual PC hands over a key and switches it on, for this run only.
secret() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(base64 -w0)"; }
login=$(secret ssh.authorized_keys.root <"$key.pub")
start=$(printf '[Unit]\nWants=sshd.service\n' | secret systemd.unit-dropin.multi-user.target)
Xvfb "$screen" -screen 0 2080x1300x24 >/dev/null 2>&1 & xvfb=$!
sleep 2
DISPLAY=$screen qemu-system-x86_64 -machine q35,accel=kvm -smp 2 -m 5120 "${machine[@]}" \
    -smbios "$login" -smbios "$start" \
    -device qemu-xhci -drive file="$stick",if=none,id=stick,format=raw,snapshot=on \
    -device usb-storage,drive=stick,removable=on,bootindex=1 \
    -drive file="$out/own-drive.raw",if=virtio,format=raw \
    -device virtio-vga-gl,xres=1280,yres=800 -display sdl,gl=on -device intel-hda -device hda-duplex \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$port"-:22 \
    -serial file:"$out/serial.log" >"$out/qemu.log" 2>&1 & qemu=$!
trap 'kill $qemu $xvfb 2>/dev/null; rm -f "$out/own-drive.raw" "$out/vars.fd"; [[ "$way" == stick-* ]] || rm -f "$stick"' EXIT

sleep 25; photo 0-menu
if ! wait_for 300 root true; then
    photo 1-stuck; note "Starts" "❌ FAIL"; tail -30 "$out/serial.log" "$out/qemu.log"; exit 1
fi
note "Starts" "✅ pass"
check "Logs in and shows the desktop by itself" wait_for 90 user is-active niri.service
check "Bar and menus start" wait_for 60 user is-active dms.service
check "Nothing on the screen looks like a fault while it starts" root '! journalctl -b -o short-monotonic --no-pager | grep -E "initqueue.*(FATAL|rror)"'
check "Nothing failed to start" root 'f=$(systemctl --failed --no-legend --plain); echo "$f"; [ -z "$f" ]'
check "Has room for new files" root '[ "$(df --output=avail -BM /run | tail -1 | tr -dc 0-9)" -gt 3000 ]'
check "Knows where to get apps" root 'flatpak remotes --system --columns=name | tee /dev/stderr | grep -qx flathub'
check "Finds the app store there" root 'flatpak remote-info --system flathub io.github.kolunmi.Bazaar'
check "The PC's own drive is not in use" root '! grep -E "^/dev/vda" /proc/mounts /proc/swaps'
sleep 20; photo 2-desktop
check "The first window opens in the middle, not at the edge" root "NIRI_SOCKET=\$(ls /run/user/*/niri.*.sock | head -n1) niri msg --json windows | jq -e 'any(.app_id == \"org.myos.welcome\" and .is_floating)'"
# Some networks hand out a name. The PC must not take it over: it would show up in the terminal.
check "The PC keeps its own name" root '. /etc/os-release; echo "$(uname -n), expected $DEFAULT_HOSTNAME"; [ "$(uname -n)" = "$DEFAULT_HOSTNAME" ]'
root 'cat /proc/cmdline; free -m; df -h; lsblk -f; systemctl --failed --no-pager; journalctl -b -p warning --no-pager | tail -60; dmesg | grep -i -E "nvrm|nvidia|nouveau"' >"$out/details.txt" 2>&1
root "systemctl poweroff" >/dev/null 2>&1; wait_for 60 bash -c "! kill -0 $qemu 2>/dev/null"
kill "$qemu" 2>/dev/null; sleep 1
check "The PC's own drive did not change at all" [ "$before" = "$(sha256sum <"$out/own-drive.raw")" ]
exit $((failures > 0))
