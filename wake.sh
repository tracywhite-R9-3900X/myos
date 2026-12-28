#!/bin/bash
# Secure Boot: does our start menu start another signed Linux?
cd out; sudo chown -R "$USER" .
(cd .. && cp tests/pretend-linux.sh /tmp/p.sh); mkdir deb; (cd deb; apt-get download -q shim-signed grub-efi-amd64-signed >/dev/null; for f in *.deb; do dpkg -x $f x; done)
bash /tmp/p.sh signed latest.img 1400M 900M >/dev/null 2>&1; cp latest.img previous.img
cp --remove-destination deb/x/usr/lib/shim/shimx64.efi.signed.previous /tmp/prev.efi; mcopy -o -i previous.img@@1M /tmp/prev.efi ::/EFI/ubuntu/shimx64.efi
U=$(sudo blkid -p -O $((2048*512)) -o value -s UUID latest.img); echo "EFI part of the other Linux: $U"
python3 - "$U" >lines <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("o", "../system_files/usr/share/myos/other-linux.py"); o = importlib.util.module_from_spec(importlib.util.spec_from_loader("o", l)); l.exec_module(o)
print("\n".join(o.entries([{"name": "Ubuntu", "id": "ubuntu", "uuid": "b1", "inside": ""}], [{"uuid": sys.argv[1], "path": "/EFI/ubuntu/shimx64.efi", "folder": "ubuntu"}], [], [], False, True)[0][1]))
PY
truncate -s 100M ours.img; sgdisk -n1:2048:0 -t1:ef00 ours.img >/dev/null; mformat -i ours.img@@1M -F -v OURS ::
mcopy -s -i ours.img@@1M EFI ::/
printf '%s\n' 'serial --unit=0' 'terminal_output serial console' 'echo "MENU OPEN"' "$(cat lines)" 'echo "root is $root"' 'boot' 'sleep 20' >ours.cfg
d=$(ls EFI | grep -iv boot | head -1); echo "our folder: $d"; mcopy -o -i ours.img@@1M ours.cfg ::/EFI/$d/grub.cfg; mdir -i ours.img@@1M -/ -b ::/EFI
run() { cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd $1.fd
    timeout 40 qemu-system-x86_64 -machine q35,accel=kvm,smm=on -global ICH9-LPC.disable_s3=1 -global driver=cfi.pflash01,property=secure,value=on -m 512 -display none -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.ms.fd -drive if=pflash,format=raw,file=$1.fd \
        -drive file=ours.img,if=none,id=a,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=a,bootindex=1 -drive file=$1.img,if=none,id=b,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=b -net none -serial file:$1.txt >/dev/null 2>&1
    printf '%-20s %s\n' "$1" "$(grep -aq 'PRETEND LINUX HAS STARTED' $1.txt && echo STARTED || echo 'no')"; }
run latest & run previous & wait
for f in latest previous; do echo "--- $f"; strings $f.txt | sed 's/\[[0-9;]*[HmJ]//g' | grep -v "^ *$\|=3h" | tail -25 | cut -c1-160; done
