#!/usr/bin/env bash
# Starts the OS in a window on a normal Linux PC. It changes nothing on that PC: the virtual one never
# sees the real drives.
# Usage: vm.sh [--iso] [--safe] [file.iso or file.zip]
#   (nothing)  a virtual PC with its own pretend drive, which is one file. It starts from the ISO, where you can
#              look around and install. Once installed, it starts that. Everything stays until the file is deleted.
#   --iso      starts from the ISO again, also when something is installed already. For trying a newer one.
#   --safe     draws with the processor instead of the graphics card. Slow, but works when the window stays black.
set -euo pipefail

say() { printf '%s\n' "$*"; }
fail() { printf '\n%s\n' "$*" >&2; exit 1; }

safe=no again=no file=
for word in "$@"; do
    case "$word" in --safe) safe=yes ;; --iso) again=yes ;; --install) ;; -*) fail "Unknown option: $word" ;; *) file=$word ;; esac
done

# --- Find the ISO. GitHub packs it in a zip file.
downloads=$(xdg-user-dir DOWNLOAD 2>/dev/null || true)
[[ -d "$downloads" && "$downloads" != "$HOME" ]] || downloads=$HOME/Downloads
# The older separate try-out and installer files do not count.
newest() { find "$downloads" -maxdepth 1 -type f -name "$1" ! -name '*-live-*' ! -name '*-installer-*' -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -n 1 | cut -d' ' -f2-; }
# The virtual PC that keeps its things: its drive, and what a real PC keeps in its firmware.
home=${XDG_DATA_HOME:-$HOME/.local/share}/nocturne-vm
disk=$home/drive.qcow2 firmware=$home/firmware.fd
installed=no
# An empty drive file is under 1 MB. An installed system is several GB.
if [[ -f "$disk" ]] && (($(stat -c %b "$disk") * 512 > 2000000000)); then installed=yes; fi
# A file name means: start that one.
[[ -z "$file" ]] || again=yes
[[ "$again" == no ]] || installed=no
if [[ -z "$file" && "$installed" == no ]]; then
    zip=$(newest "nocturne-*.zip") iso=$(newest "nocturne-*.iso")
    file=$iso
    if [[ -n "$zip" && (-z "$iso" || "$zip" -nt "$iso") ]]; then file=$zip; fi
fi
[[ "$installed" == yes && -z "$file" ]] || [[ -f "$file" ]] || fail "No ISO found in $downloads. Download it first, then run this again."
if [[ "$file" == *.zip ]]; then
    say "Unpacking $(basename "$file"). This takes a minute."
    folder=$(dirname "$file") name=
    if command -v bsdtar >/dev/null; then
        name=$(bsdtar -tf "$file" | grep '\.iso$' | head -n 1) && bsdtar -xmf "$file" -C "$folder" "$name"
    elif command -v unzip >/dev/null; then
        name=$(unzip -Z1 "$file" | grep '\.iso$' | head -n 1) && unzip -oq "$file" "$name" -d "$folder"
    else
        fail "Open the zip file by hand first, then run this again."
    fi || fail "The zip file is damaged or not finished. Download it again."
    file=$folder/$name
    touch "$file"
fi

# --- Is this PC ready for it?
command -v qemu-system-x86_64 >/dev/null || fail "QEMU is missing. On Arch or CachyOS: sudo pacman -S qemu-desktop"
[[ -r /dev/kvm && -w /dev/kvm ]] || fail "This PC cannot run virtual machines right now: /dev/kvm is not usable."
offers() { # what, name: can this QEMU do it?
    local answer; answer=$(qemu-system-x86_64 "-$1" help 2>&1) || true
    grep -qE "(^|\")$2(\"|\$)" <<<"$answer"
}
offers device virtio-vga-gl || fail "A part of QEMU is missing. On Arch or CachyOS: sudo pacman -S qemu-desktop"
window=
for kind in sdl gtk; do
    if offers display "$kind"; then window=$kind; break; fi
done
[[ -n "$window" ]] || fail "A part of QEMU is missing. On Arch or CachyOS: sudo pacman -S qemu-desktop"

# What is free right now minus 2.5 GB for the PC itself, between 4 and 6 GB. An app needs 5 GB to fit
# (measured with the app store: 4 GB is too little).
free=$(($(sed -n 's/^MemAvailable: *\([0-9]*\) kB/\1/p' /proc/meminfo) / 1024))
((free >= 5000)) || fail "Only $free MB of memory is free. Close some programs (a browser helps most) and run this again."
memory=$((free - 2500)); ((memory >= 4096)) || memory=4096; ((memory <= 6144)) || memory=6144
cores=$(($(nproc) / 2)); ((cores >= 2)) || cores=2; ((cores <= 6)) || cores=6

# shellcheck disable=SC2054 # the commas belong to QEMU
args=(-machine q35,accel=kvm -cpu host -smp "$cores" -m "$memory" -name "Nocturne"
    -device qemu-xhci -device usb-tablet
    -device virtio-vga-gl,xres=1280,yres=800 -display "$window,gl=on"
    -nic user,model=virtio-net-pci)

mkdir -p "$home"
if [[ ! -f "$disk" ]]; then
    room=$(($(df --output=avail -k "$home" | tail -n 1) / 1024 / 1024))
    ((room >= 25)) || fail "Only $room GB of room is left on your drive. The virtual PC needs about 25 GB."
    # On btrfs, a virtual drive gets slow unless copying on every write is off.
    chattr +C "$home" 2>/dev/null || true
    qemu-img create -q -f qcow2 "$disk" 60G || fail "The pretend drive could not be made."
fi
# The drive comes first. While it is empty, the PC goes on to the stick by itself.
first=1 second=2
[[ "$again" == no ]] || { first=2 second=1; }
# shellcheck disable=SC2054
args+=(-drive "file=${disk//,/,,},if=none,id=drive,format=qcow2,discard=unmap" -device "virtio-blk-pci,drive=drive,bootindex=$first")
if [[ "$installed" == no ]]; then
    # shellcheck disable=SC2054
    args+=(-drive "file=${file//,/,,},if=none,id=stick,format=raw,snapshot=on"
        -device "usb-storage,drive=stick,removable=on,bootindex=$second")
fi

# Start like a modern PC when the files for that are there. Otherwise like an old one, which works too.
for code in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/edk2/ovmf/OVMF_CODE.fd; do
    vars=${code/CODE/VARS}
    if [[ -r "$code" && -r "$vars" ]]; then
        [[ -f "$firmware" ]] || install -m 600 "$vars" "$firmware"
        args+=(-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=${firmware//,/,,}")
        break
    fi
done
# Sound only where it is running, because QEMU stops when it cannot reach it.
sockets=${XDG_RUNTIME_DIR:-/run/user/$UID}
for sound in pipewire pa; do
    socket=$sockets/pipewire-0; [[ "$sound" == pipewire ]] || socket=$sockets/pulse/native
    if [[ -S "$socket" ]] && offers audiodev "$sound"; then
        # shellcheck disable=SC2054
        args+=(-audiodev "$sound,id=sound" -device intel-hda -device hda-duplex,audiodev=sound)
        break
    fi
done
if [[ "$safe" == yes ]]; then
    export LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa
    mesa=/usr/share/glvnd/egl_vendor.d/50_mesa.json
    if [[ -r "$mesa" ]]; then export __EGL_VENDOR_LIBRARY_FILENAMES=$mesa; fi
fi

log=$downloads/nocturne-vm.log
what=$(basename "$file"); [[ "$installed" == no ]] || what="your installed Nocturne"
say "Starting $what with $memory MB of memory and $cores processor cores."
say
if [[ "$installed" == yes ]]; then
    say "  Log in with the password you chose."
else
    say "  The first start takes 1 to 3 minutes. The desktop opens by itself, no password."
    say "  Look around, or press Install there. The only drive it can see is the pretend one."
    say "  Once installed, the same line starts your installed system."
    ((memory >= 5120)) || say "  Too little memory is free to add apps before installing. Close some programs first if you want to try that."
fi
say "  Keys such as the Windows key go to your own desktop. Press Ctrl+Alt+G to send them to the window,"
say "  and Ctrl+Alt+G again to get them back."
say "  Done? Shut it down from its own menu. Closing the window is like pulling the plug."
say "  It is all in the folder $home. Delete that folder to start over."
say
{ date; echo "safe=$safe window=$window memory=$memory cores=$cores"; qemu-system-x86_64 --version | head -n 1; } >"$log"
if ! qemu-system-x86_64 "${args[@]}" >>"$log" 2>&1; then
    tail -n 5 "$log" >&2
    fail "It stopped with an error. Try again with --safe at the end. If that fails too, send the file $log"
fi
[[ "$safe" == yes ]] || say "Did the window stay black? Run the same line again with --safe at the end."
