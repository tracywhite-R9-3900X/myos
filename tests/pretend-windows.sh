#!/usr/bin/env bash
# A pretend Windows that only says "PRETEND WINDOWS HAS STARTED", on the serial port. To test two systems on one PC.
#   pretend-windows.sh program FILE     what starts Windows on a modern PC (bootmgfw.efi)
#   pretend-windows.sh drive FILE       a whole drive with that on it
#   pretend-windows.sh old-drive FILE   the same for an old PC, where Windows starts from the first bytes of its partition
# Needs grub-efi-amd64-bin, gdisk, fdisk, dosfstools, ntfs-3g and sudo.
set -euo pipefail
kind=$1 file=$2 work=$(mktemp -d)

program() {
    printf '%s\n' 'serial --unit=0' 'terminal_output serial' 'echo "PRETEND WINDOWS HAS STARTED"' 'sleep 600' >"$work/start.cfg"
    grub-mkimage -O x86_64-efi -o "$1" -p /none -c "$work/start.cfg" serial echo sleep terminal normal
}
case "$kind" in
    program) program "$file" ;;
    drive)
        truncate -s 2G "$file" # "Bring my files over" leaves out very small ones, which Windows keeps for itself
        sgdisk -n1:0:+100M -t1:ef00 -n2:0:+16M -t2:0c01 -n3:0:0 -t3:0700 "$file" >/dev/null
        loop=$(sudo losetup -fP --show "$(realpath "$file")")
        sudo mkfs.vfat -F32 -n SYSTEM "${loop}p1" >/dev/null
        sudo mkfs.ntfs -Q -q -L Windows "${loop}p3" >/dev/null 2>&1
        program "$work/bootmgfw.efi"; mkdir "$work/disk"
        sudo mount "${loop}p1" "$work/disk"
        sudo install -D "$work/bootmgfw.efi" "$work/disk/EFI/Microsoft/Boot/bootmgfw.efi"
        sudo umount "$work/disk"
        sudo ntfs-3g "${loop}p3" "$work/disk"
        sudo python3 -I "$(dirname "$0")/pretend-person.py" "$work/disk/Users/Maria"
        sudo mkdir -p "$work/disk/Users/Public/Documents"
        sudo umount "$work/disk"; sudo losetup -d "$loop"
        ;;
    old-drive)
        truncate -s 200M "$file"
        echo 'start=2048, type=7, bootable' | sfdisk -q "$file"
        loop=$(sudo losetup -fP --show "$(realpath "$file")")
        sudo mkfs.ntfs -Q -q -p 2048 -L Windows "${loop}p1" >/dev/null 2>&1
        echo x >"$work/bootmgr"; sudo ntfscp -q "${loop}p1" "$work/bootmgr" bootmgr
        sudo losetup -d "$loop"
        # 16-bit code: takes the letters at the end one by one, and writes each to the screen (int 0x10) and to the serial
        # port (0x3f8). It starts after the drive's own description, which is in the same first bytes.
        python3 - "$file" <<'PY'
import sys
code = bytes.fromhex("fa31c08ed88ed0bc007cbe787cac84c0740fb40ebb070050cd1058baf803eeebecf4ebfd") + b"PRETEND WINDOWS HAS STARTED\r\n\0"
with open(sys.argv[1], "r+b") as drive:
    drive.seek(2048 * 512 + 84)
    drive.write(code.ljust(426, b"\0") + b"\x55\xaa")
PY
        ;;
    *) echo "Unknown: $kind" >&2; exit 2 ;;
esac
rm -r "$work"
