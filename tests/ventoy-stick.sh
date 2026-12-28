#!/usr/bin/env bash
# Makes a pretend Ventoy stick with our ISO on it, the way a person does: install Ventoy, copy the file.
# Usage: VENTOY=folder of the unpacked Ventoy download ventoy-stick.sh ISO FILE
set -euo pipefail
iso=$1 stick=$2 work=$(mktemp -d)
truncate -s 12G "$stick"
loop=$(sudo losetup -fP --show "$(realpath "$stick")")
trap 'sudo umount "$work" 2>/dev/null || true; sudo losetup -d "$loop"; rmdir "$work"' EXIT
(cd "$VENTOY" && printf 'y\ny\n' | sudo sh Ventoy2Disk.sh -I "$loop")
sudo partprobe "$loop"; sleep 2
sudo mount "${loop}p1" "$work" || sudo mount.exfat-fuse "${loop}p1" "$work"
sudo cp "$iso" "$work/myos-live.iso"; sudo mkdir -p "$work/ventoy"
# The person picks the ISO in Ventoy's menu. This picks it after 3 seconds instead.
printf '%s' '{"control":[{"VTOY_MENU_TIMEOUT":"3"},{"VTOY_DEFAULT_IMAGE":"/myos-live.iso"},{"VTOY_SECONDARY_BOOT_MENU":"0"}]}' |
    sudo tee "$work/ventoy/ventoy.json" >/dev/null
