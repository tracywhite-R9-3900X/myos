#!/usr/bin/env bash
# Another Linux that only says "PRETEND LINUX HAS STARTED", on the serial port. To test two systems on one PC.
#   pretend-linux.sh modern FILE DRIVE SYSTEM   a modern PC: partitions for EFI and for the system
#   pretend-linux.sh signed FILE DRIVE SYSTEM   the same with Ubuntu's own start programs, which Microsoft signed, for a PC with Secure Boot
#   pretend-linux.sh old FILE DRIVE SYSTEM      an old PC: one partition, and its start program in the first bytes of the drive
#   pretend-linux.sh old-gpt FILE DRIVE SYSTEM  an old PC with the new kind of partition list: its start program has a small partition of its own
#   pretend-linux.sh limine FILE DRIVE SYSTEM   an old PC, with a menu of Limine instead of GRUB, and a real kernel. It looks like CachyOS
# DRIVE and SYSTEM are sizes, such as 50G and 12G. What the system does not take stays free. It looks like Arch: btrfs, with everything
# in a part called "@". The kernel is the one of the PC that runs this. Needs gcc, cpio, grub-common, grub-pc-bin, grub-efi-amd64-bin, gdisk, fdisk, dosfstools, btrfs-progs and sudo.
set -euo pipefail
kind=$1 file=$2 drive=$3 system=$4 work=$(mktemp -d) grub=/usr/lib/grub/i386-pc list=msdos
truncate -s "$drive" "$file"
case "$kind" in
    modern | signed) sgdisk -n1:0:+300M -t1:ef00 -n2:0:+"$system" -t2:8300 "$file" >/dev/null; part=2 ;;
    old) echo "start=2048, size=$system, type=83, bootable" | sfdisk -q "$file"; part=1 ;;
    old-gpt) sgdisk -n1:0:+1M -t1:ef02 -n2:0:+"$system" -t2:8300 "$file" >/dev/null; part=2 kind=old list=gpt ;;
    limine) printf '%s\n' 'start=2048, size=300M, type=c, bootable' "size=$system, type=83" | sfdisk -q "$file"; part=2 ;;
    *) echo "Unknown: $kind" >&2; exit 2 ;;
esac
loop=$(sudo losetup -fP --show "$(realpath "$file")")
name="Arch Linux" id=arch label=arch
case "$kind" in signed) name="Ubuntu 26.04 LTS" id=ubuntu ;; limine) name=CachyOS id=cachyos label=cachyos ;; esac
sudo mkfs.btrfs -q -f -L "$label" "${loop}p$part"
mkdir "$work/disk"; at=$work/disk/@
sudo mount "${loop}p$part" "$work/disk"
sudo btrfs -q subvolume create "$at"
sudo mkdir -p "$at/etc" "$at/usr/lib" "$at/home/me/Pictures" "$at/boot/grub/i386-pc"
printf '%s\n' "NAME=\"$name\"" "PRETTY_NAME=\"$name\"" "ID=$id" | sudo tee "$at/usr/lib/os-release" >/dev/null
sudo ln -s ../usr/lib/os-release "$at/etc/os-release"
head -c 30000000 /dev/urandom | sudo tee "$at/home/me/Pictures/cat.jpg" >/dev/null
# Its own list of what to start, with its own settings next to it.
printf '%s\n' 'serial --unit=0' 'terminal_output serial console' load_env \
    'if [ "$saved_entry" = "its-own" ]; then echo "PRETEND LINUX HAS STARTED"; else echo "These are not its own settings: $saved_entry"; fi' \
    'sleep 600' | sudo tee "$at/boot/grub/grub.cfg" >/dev/null
sudo grub-editenv "$at/boot/grub/grubenv" create
sudo grub-editenv "$at/boot/grub/grubenv" set saved_entry=its-own
if [[ "$kind" == old ]]; then
    sudo cp "$grub"/*.mod "$grub"/*.lst "$grub/boot.img" "$at/boot/grub/i386-pc/"
    grub-mkimage -O i386-pc -p "(,$list$part)/@/boot/grub" -o "$work/core.img" biosdisk "part_$list" btrfs
    sudo cp "$work/core.img" "$at/boot/grub/i386-pc/"
fi
uuid=$(sudo blkid -o value -s UUID "${loop}p$part")
sudo umount "$work/disk"
if [[ "$kind" == limine ]]; then
    mkdir -p "$work/files/proc"
    gcc -static -O1 -o "$work/files/init" -x c - <<'C'
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <unistd.h>
int main(void) {
    static char said[4096];
    mount("proc", "/proc", "proc", 0, 0);
    FILE *f = fopen("/proc/cmdline", "r");
    if (f) fread(said, 1, sizeof said - 1, f);
    // The kernel writes to the same place, and once did so in the middle of our line. From here on it is quiet.
    FILE *quiet = fopen("/proc/sys/kernel/printk", "w");
    if (quiet) { fputs("1", quiet); fclose(quiet); }
    sleep(2);
    printf(strstr(said, "its-own") ? "PRETEND LINUX HAS STARTED\n" : "These are not its own settings: %s\n", said);
    fflush(stdout);
    for (;;) sleep(600);
}
C
    (cd "$work/files" && find . | cpio --quiet -o -H newc) >"$work/initramfs"
    sudo mkfs.vfat -F32 -n BOOT "${loop}p1" >/dev/null
    sudo mount "${loop}p1" "$work/disk"
    sudo mkdir -p "$work/disk/4f/linux-cachyos"
    sudo cp "/boot/vmlinuz-$(uname -r)" "$work/disk/4f/linux-cachyos/vmlinuz-linux-cachyos"
    sudo cp "$work/initramfs" "$work/disk/4f/linux-cachyos/initramfs"
    printf '%s\n' 'timeout: 5' '' '/+CachyOS' '  //linux-cachyos' '  protocol: linux' '  module_path: boot():/4f/linux-cachyos/initramfs#ab12' \
        '  path: boot():/4f/linux-cachyos/vmlinuz-linux-cachyos#cd34' "  cmdline: root=UUID=$uuid rw rootflags=subvol=/@ console=ttyS0 its-own" |
        sudo tee "$work/disk/limine.conf" >/dev/null
    sudo umount "$work/disk"
fi
if [[ "$kind" == modern || "$kind" == signed ]]; then
    printf '%s\n' "search --no-floppy --fs-uuid --set=root $uuid" 'set prefix=($root)/@/boot/grub' 'configfile $prefix/grub.cfg' >"$work/start.cfg"
    grub-mkimage -O x86_64-efi -o "$work/grubx64.efi" -p /none -c "$work/start.cfg" \
        part_gpt btrfs search search_fs_uuid configfile serial echo sleep terminal normal loadenv test
    sudo mkfs.vfat -F32 -n EFI "${loop}p1" >/dev/null
    sudo mount "${loop}p1" "$work/disk"
    if [[ "$kind" == signed ]]; then
        (cd "$work" && apt-get download -q shim-signed grub-efi-amd64-signed >/dev/null && for file in *.deb; do dpkg -x "$file" signed; done)
        # Not the one called "previous": PCs refuse it since it has known holes.
        sudo install -D "$work/signed/usr/lib/shim/shimx64.efi.signed.latest" "$work/disk/EFI/ubuntu/shimx64.efi"
        sudo install -D "$work/signed/usr/lib/grub/x86_64-efi-signed/grubx64.efi.signed" "$work/disk/EFI/ubuntu/grubx64.efi"
        sudo install -D -m644 "$work/start.cfg" "$work/disk/EFI/ubuntu/grub.cfg"
    else
        sudo install -D "$work/grubx64.efi" "$work/disk/EFI/arch/grubx64.efi"
        sudo install -D "$work/grubx64.efi" "$work/disk/EFI/BOOT/BOOTX64.EFI"
    fi
    sudo umount "$work/disk"
fi
sudo losetup -d "$loop"
[[ "$kind" == old ]] && python3 - "$file" "$work/core.img" "$grub/boot.img" "$list" <<'PY'
# The same as grub-install does: the first 512 bytes load what comes after them. With a GPT, the list of partitions is there,
# so they load the first partition instead (it starts at sector 2048), and its first sector says where the rest is.
import sys
drive, core, boot = sys.argv[1], bytearray(open(sys.argv[2], "rb").read()), bytearray(open(sys.argv[3], "rb").read())
start = 2048 if sys.argv[4] == "gpt" else 1
with open(drive, "r+b") as f:
    old = f.read(512)
    boot[0x03:0x5A], boot[0x1B8:0x200] = old[0x03:0x5A], old[0x1B8:0x200] # what the drive says about itself, and the list of partitions
    boot[0x5C:0x64] = start.to_bytes(8, "little")
    core[0x1F4:0x1FC] = (start + 1).to_bytes(8, "little")
    f.seek(0); f.write(boot)
    f.seek(start * 512); f.write(core)
PY
rm -r "$work"
