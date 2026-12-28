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
# exactly what our system writes for the other Linux
python3 - "$U" >lines <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("o", "../system_files/usr/share/myos/other-linux.py"); o = importlib.util.module_from_spec(importlib.util.spec_from_loader("o", l)); l.exec_module(o)
print("\n".join(o.entries([{"name": "Arch Linux", "id": "arch", "uuid": "b1", "inside": ""}], [{"uuid": sys.argv[1], "path": "/EFI/arch/grubx64.efi", "folder": "arch"}], [], False, True)[0][1]))
PY
cat lines
mk real "$(cat lines)
echo ROOT \$root
boot"
run() { # our disk, bus of the other, bootindex or not
    local name=$1-$2-${3:+first} other; cp /usr/share/OVMF/OVMF_VARS_4M.fd $name.fd
    case $2 in virtio) other="-device virtio-blk-pci,drive=b" ;; nvme) other="-device nvme,serial=x,drive=b" ;; sata) other="-device ide-hd,drive=b" ;; usb) other="-device qemu-xhci -device usb-storage,drive=b" ;; esac
    timeout 22 qemu-system-x86_64 -machine q35,accel=kvm -m 512 -display none -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$name.fd \
        -drive file=$1.img,if=none,id=a,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=a$3 -drive file=linux.img,if=none,id=b,format=raw,snapshot=on,file.locking=off $other -net none -serial file:$name.txt >/dev/null 2>&1
    printf '%-40s %s\n' "$1 other=$2 ${3:-no order}" "$(grep -aq 'PRETEND LINUX HAS STARTED' $name.txt && echo STARTED || echo 'no')"
}
for bus in virtio nvme sata usb; do for o in "" ,bootindex=1; do run real $bus "$o" & done; done; wait
for f in real-nvme-first real-sata-first; do echo "--- $f"; strings $f.txt | sed 's/\[[0-9;]*[HmJ]//g' | grep -v "^ *$\|=3h\|^BdsDxe" | head -20 | cut -c1-150; done
