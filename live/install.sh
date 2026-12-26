#!/usr/bin/env bash
# Turns the OS image into one that runs from an ISO. Runs inside the image while it is being built.
# The method is image-builder's "generic-iso", which Bazzite uses too.
set -euo pipefail
[[ "$KEYBOARD" =~ ^[a-z]{2}$ ]] || { echo "The keyboard must be two letters, such as pt." >&2; exit 1; }

cp -a /ctx/live/files/. /
mkdir -p "$(realpath -m /root)" "$(realpath -m /home)"

# Start files that can find the system inside an ISO.
# image-builder also runs its ISO tools from inside this image. It has an option for a separate tools
# image, but ignores it for this kind of ISO (manifestForGenericISO, December 2026).
dnf5 -y install --setopt=install_weak_deps=False dracut-live grub2-efi-x64-cdboot xorriso isomd5sum squashfs-tools
for tool in xorrisofs implantisomd5 mksquashfs grub2-mkimage python3 podman; do
    [[ -x "/usr/bin/$tool" ]] || { echo "/usr/bin/$tool is missing, so the ISO cannot be made." >&2; exit 1; }
done
kernels=(/usr/lib/modules/*/vmlinuz)
kernel=$(basename "$(dirname "${kernels[0]}")")
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$kernel" --reproducible --add dmsquash-live --force \
    "/usr/lib/modules/$kernel/initramfs.img"
lsinitrd "/usr/lib/modules/$kernel/initramfs.img" >/tmp/start-files
grep -q dmsquash-live-root /tmp/start-files || { echo "The start files cannot start from an ISO." >&2; exit 1; }

# A user that is logged in right away. No password, but remote login is off, so only the person at
# the PC can use it. Everything it does is gone after a restart.
useradd -m -G wheel live
passwd -d live
echo 'live ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/live
chmod 0440 /etc/sudoers.d/live
printf '\n[initial_session]\ncommand = "niri-session"\nuser = "live"\n' >>/etc/greetd/config.toml

mkdir -p /etc/X11/xorg.conf.d
cat >/etc/X11/xorg.conf.d/00-keyboard.conf <<CONF
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "$KEYBOARD"
EndSection
CONF

# These belong to an installed system.
for unit in myos-auto-update.timer bootloader-update.service bootc-fetch-apply-updates.service \
    greenboot-healthcheck.service greenboot-set-rollback-trigger.service; do
    systemctl mask "$unit"
done
systemctl enable myos-live-space.service
systemctl --global enable myos-live-apps.service

# image-builder looks for the start menu's files here.
mkdir -p /boot/efi /usr/lib/image-builder/bootc
cp -a /usr/lib/efi/*/*/EFI /boot/efi/
python3 - <<'PY'
import glob, platform, tomllib
name = platform.freedesktop_os_release()["NAME"]
label = "MYOS-LIVE"
base = f"/images/pxeboot/vmlinuz root=live:CDLABEL={label} rd.live.image enforcing=0"
# An installed system reads these settings by itself. An ISO has to be told.
extra = [arg for f in sorted(glob.glob("/usr/lib/bootc/kargs.d/*.toml")) for arg in tomllib.load(open(f, "rb"))["kargs"]]
menu = [(f"Try {name} (your drives are not changed)", " ".join([base, "quiet", *extra]))]
if glob.glob("/usr/share/myos/nvidia-version"):
    off = "module_blacklist=nvidia,nvidia_modeset,nvidia_drm,nvidia_uvm"
    menu.append((f"Try {name} with the basic NVIDIA driver (if the first one shows no picture)", f"{base} {off}"))
menu.append(("Show start messages (to find problems)", " ".join([base, *extra, "systemd.show_status=1"])))
with open("/usr/lib/image-builder/bootc/iso.yaml", "w") as out:
    out.write(f'label: "{label}"\ngrub2:\n  timeout: 5\n  entries:\n')
    for name, line in menu:
        out.write(f'    - name: "{name}"\n      linux: "{line}"\n      initrd: "/images/pxeboot/initrd.img"\n')
PY
cat /usr/lib/image-builder/bootc/iso.yaml

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/tmp/*
