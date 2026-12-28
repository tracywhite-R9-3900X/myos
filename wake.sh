#!/bin/bash
# Old PC: does our start menu start a system that has Limine?
cd out; sudo chown -R "$USER" .
(cd .. && tests/pretend-linux.sh limine out/limine.img 2G 1500M) >/dev/null 2>&1; ls -la limine.img
truncate -s 200M ours.img; printf 'start=2048, type=c, bootable\n' | sfdisk -q ours.img; L=$(sudo losetup -fP --show ours.img); sudo mkfs.vfat -F32 ${L}p1 >/dev/null
S=$(sudo losetup -fP --show limine.img); U=$(sudo blkid -o value -s UUID ${S}p1); R=$(sudo blkid -o value -s UUID ${S}p2); sudo mkdir -p /mnt/s; sudo mount -o ro ${S}p1 /mnt/s; ls -laR /mnt/s | head -30; sudo file /mnt/s/4f/linux-cachyos/*; sudo umount /mnt/s; sudo losetup -d $S
sudo podman run --rm --privileged --security-opt label=disable -v /dev:/dev localhost/myos:latest bash -c "mkdir -p /m; mount ${L}p1 /m; grub2-install --target=i386-pc --boot-directory=/m $L; cat >/m/grub2/grub.cfg <<E
serial --unit=0
terminal_output serial console
echo \"MENU OPEN\"
search --no-floppy --fs-uuid --set=root $U
echo \"root is \\\$root\"
linux /4f/linux-cachyos/vmlinuz-linux-cachyos root=UUID=$R rw rootflags=subvol=/@ console=ttyS0 its-own
echo \"kernel loaded\"
initrd /4f/linux-cachyos/initramfs
echo \"initrd loaded\"
boot
sleep 20
E
umount /m"; sudo losetup -d $L
run() { timeout 45 qemu-system-x86_64 -machine q35,accel=kvm -cpu $2 -m $3 -display none -drive file=ours.img,if=none,id=a,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=a,bootindex=1 -drive file=limine.img,if=ide,format=raw,snapshot=on,file.locking=off -net none -serial file:$1.txt >/dev/null 2>&1
    printf '%-20s %s\n' "$1" "$(grep -aq 'PRETEND LINUX HAS STARTED' $1.txt && echo STARTED || echo 'no')"; }
run nehalem Nehalem 2048 & run host host 2048 & run small Nehalem 5120 & wait
for f in nehalem host small; do echo "--- $f"; strings $f.txt | sed 's/\[[0-9;]*[HmJ]//g' | grep -v "^ *$" | (head -12; echo ...; tail -14) | cut -c1-180; done
