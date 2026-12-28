#!/bin/bash
cd out; sudo chown -R "$USER" .
strings -a grubx64.efi | grep -i "connectefi\|connect all\|pciroot" | sort -u | head
../tests/pretend-linux.sh modern linux.img 1400M 900M >/dev/null 2>&1
U=$(sudo blkid -p -O $((2048*512)) -o value -s UUID linux.img); echo "EFI part of the other Linux: $U"
mk() { # name, command before the search
    truncate -s 100M $1.img; sgdisk -n1:2048:0 -t1:ef00 $1.img >/dev/null; mformat -i $1.img@@1M -F -v OURS ::; mmd -i $1.img@@1M ::/EFI ::/EFI/BOOT ::/EFI/fedora
    mcopy -i $1.img@@1M grubx64.efi ::/EFI/BOOT/BOOTX64.EFI
    printf '%s\n' 'serial --unit=0' 'terminal_output serial console' 'echo "MENU OPEN"' 'ls' "$2" 'ls' 'insmod part_gpt' 'insmod fat' 'insmod chain' "search --no-floppy --fs-uuid --set=root $U" 'echo "root is $root"' 'chainloader "/EFI/arch/grubx64.efi"' 'boot' 'sleep 20' >$1.cfg
    mcopy -i $1.img@@1M $1.cfg ::/EFI/fedora/grub.cfg
}
mk plain 'echo'; mk pciroot 'connectefi pciroot'; mk twice 'connectefi pciroot
ls
connectefi pciroot'; mk both 'connectefi pciroot
ls
connectefi scsi'; mk handles 'lsefi'
run() { # our disk, bus of the other, bootindex or not
    local name=$1-$2-${3:+first} other; cp /usr/share/OVMF/OVMF_VARS_4M.fd $name.fd
    case $2 in virtio) other="-device virtio-blk-pci,drive=b" ;; nvme) other="-device nvme,serial=x,drive=b" ;; sata) other="-device ide-hd,drive=b" ;; usb) other="-device qemu-xhci -device usb-storage,drive=b" ;; esac
    timeout 22 qemu-system-x86_64 -machine q35,accel=kvm -m 512 -display none -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$name.fd \
        -drive file=$1.img,if=none,id=a,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=a$3 -drive file=linux.img,if=none,id=b,format=raw,snapshot=on,file.locking=off $other -net none -serial file:$name.txt >/dev/null 2>&1
    printf '%-40s %s\n' "$1 other=$2 ${3:-no order}" "$(grep -aq 'PRETEND LINUX HAS STARTED' $name.txt && echo STARTED || echo 'no')"
}
run plain virtio "" & run plain nvme "" & run plain sata "" & run plain usb "" & wait
for bus in nvme sata usb; do for c in pciroot twice both handles; do run $c $bus ,bootindex=1 & done; wait; done
for f in plain-nvme- plain-sata- pciroot-nvme-first twice-nvme-first both-nvme-first pciroot-sata-first handles-nvme-first handles-sata-first; do echo "--- $f"; strings $f.txt | sed 's/\[[0-9;]*[HmJ]//g' | grep -v "^ *$\|=3h\|^BdsDxe" | grep -v "BASH\|completions\|device or file\|pager" | head -60 | cut -c1-150; done
