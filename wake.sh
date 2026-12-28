#!/bin/bash
# Old PC: does our start menu start a system that has Limine? As in the big test: four drives, our own menu settings
cd out; sudo chown -R "$USER" .
(cd .. && tests/pretend-linux.sh limine out/limine.img 2G 1500M; tests/pretend-linux.sh old out/linux.img 2G 1500M; tests/pretend-windows.sh old-drive out/windows.img) >/dev/null 2>&1; ls -la *.img
S=$(sudo losetup -fP --show limine.img); U=$(sudo blkid -o value -s UUID ${S}p1); R=$(sudo blkid -o value -s UUID ${S}p2); sudo losetup -d $S
sudo podman run --rm localhost/myos:latest bash -c 'find /usr/lib/bootupd /usr/lib/ostree -name "*.cfg" | head -20; cat /usr/lib/bootupd/grub2-static/grub-static-pre.cfg' > pre.txt; head -60 pre.txt
sudo podman run --rm localhost/myos:latest cat /usr/lib/bootupd/grub2-static/grub-static-pre.cfg > pre.cfg
ours() { # NAME, then what stands in front of the entry
truncate -s 200M $1.img; printf 'start=2048, type=c, bootable\n' | sfdisk -q $1.img; L=$(sudo losetup -fP --show $1.img); sudo mkfs.vfat -F32 ${L}p1 >/dev/null
sudo podman run --rm -i --privileged --security-opt label=disable -v /dev:/dev localhost/myos:latest bash -c "mkdir -p /m; mount ${L}p1 /m; grub2-install --target=i386-pc --boot-directory=/m $L 2>/dev/null; cat >/m/grub2/grub.cfg; umount /m" < <(cat $2; cat <<E
search --no-floppy --fs-uuid --set=root $U
linux /4f/linux-cachyos/vmlinuz-linux-cachyos root=UUID=$R rw rootflags=subvol=/@ console=ttyS0 its-own
initrd /4f/linux-cachyos/initramfs
boot
sleep 20
E
); sudo losetup -d $L; }
printf 'serial --unit=0\nterminal_output serial console\n' >plain.cfg
ours plain plain.cfg; ours real pre.cfg
Xvfb :9 -screen 0 1400x900x24 >/dev/null 2>&1 & sleep 1
run() { timeout 50 env DISPLAY=:9 qemu-system-x86_64 -machine q35,accel=kvm -cpu Nehalem -smp 2 -m 4096 $3 -drive file=$2.img,if=none,id=a,format=raw,snapshot=on,file.locking=off -device virtio-blk-pci,drive=a,bootindex=1 $4 -net none -serial file:$1.txt >/dev/null 2>&1
    printf '%-20s %s\n' "$1" "$(grep -aq 'PRETEND LINUX HAS STARTED' $1.txt && echo STARTED || echo 'no')"; }
d() { for f in "$@"; do printf -- '-drive file=%s.img,if=ide,format=raw,snapshot=on,file.locking=off ' $f; done; }
run plain-4 plain "-display none" "$(d windows linux limine)" & run real-1 real "-display none" "$(d limine)" & run real-4 real "-display none" "$(d windows linux limine)" &
run real-4-screen real "-device virtio-vga-gl -display sdl,gl=on" "$(d windows linux limine)" & sleep 30; import -display :9 -window root s.png; wait %2 %3 %4 %5
for f in plain-4 real-1 real-4 real-4-screen; do echo "--- $f"; strings $f.txt | sed 's/\[[0-9;]*[HmJ]//g' | grep -v "^ *$" | (head -5; echo ...; tail -6) | cut -c1-180; done
echo "PICTURE $(convert s.png -trim +repage -resize 1000x -quality 60 jpg:- | base64 -w0)"
