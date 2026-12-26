#!/usr/bin/env bash
# Turns the OS image into one that runs from an ISO. Runs inside the image while it is being built.
# The method is image-builder's "generic-iso", which Bazzite uses too.
set -euo pipefail
[[ "$PAYLOAD" =~ ^ghcr\.io/[a-z0-9./_-]+:[a-z0-9._-]+$ ]] || { echo "The version to install has a strange name: $PAYLOAD" >&2; exit 1; }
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

# The first window asks which keyboard it is.
mkdir -p /etc/X11/xorg.conf.d
cat >/etc/X11/xorg.conf.d/00-keyboard.conf <<CONF
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "us"
EndSection
CONF

# --- The installer: Fedora's own, started inside the running system. Bazzite does it the same way.
dnf5 -y install --setopt=install_weak_deps=False anaconda-live firefox libblockdev-btrfs libblockdev-lvm \
    libblockdev-dm udisks2-btrfs fuse-overlayfs
mkdir -p /var/lib/rpm-state
# It shows the name in this file, and picks our settings (live/files/etc/anaconda) by VARIANT_ID.
. /usr/lib/os-release
rm -f /etc/system-release
echo "$NAME release $VERSION_ID (alpha)" >/etc/system-release
sed -i '/^VARIANT_ID=/d' /usr/lib/os-release
echo 'VARIANT_ID=myos' >>/usr/lib/os-release
cat >>/usr/share/anaconda/interactive-defaults.ks <<KS

bootc --source-imgref=containers-storage:$PAYLOAD --target-imgref=$PAYLOAD
network --hostname=$DEFAULT_HOSTNAME
# SELinux is off while running from the ISO, so put its own files right for the installed system.
%post --erroronfail
restorecon -R /etc/selinux
%end
KS
# What gets installed is in here too, so installing also works without internet. Its files are the same as the
# ones this system runs from, and the ISO keeps equal files only once.
# Stacking layers on a system that is itself a stack only works with fuse-overlayfs.
cat >/etc/containers/storage.conf <<'CONF'
[storage]
driver = "overlay"
runroot = "/run/containers/storage"
graphroot = "/var/lib/containers/storage"
[storage.options.overlay]
mount_program = "/usr/bin/fuse-overlayfs"
CONF
podman --storage-opt additionalimagestore=/usr/lib/containers/storage \
    --storage-opt overlay.mount_program=/usr/bin/fuse-overlayfs save --format oci-archive "$PAYLOAD" | podman load
podman image exists "$PAYLOAD" || { echo "The version to install did not arrive." >&2; exit 1; }
[[ "$(podman info --format '{{.Store.GraphDriverName}}')" == overlay ]] || { echo "Every layer would be a full copy." >&2; exit 1; }
du -sh /var/lib/containers/storage
# The installer works in /mnt, which is a link here.
rm /mnt && mkdir /mnt
cp /usr/share/myos/welcome/PushButton.qml /usr/share/myos/live/
sed -i "s/@NAME@/$NAME/" /usr/share/applications/org.myos.install.desktop

# These belong to an installed system.
for unit in myos-auto-update.timer bootloader-update.service bootc-fetch-apply-updates.service \
    greenboot-healthcheck.service greenboot-set-rollback-trigger.service; do
    systemctl mask "$unit"
done
systemctl enable myos-live-space.service
systemctl --global enable myos-live-apps.service myos-live-window.service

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
menu = [(f"Try or install {name}", " ".join([base, "quiet", *extra]))]
if glob.glob("/usr/share/myos/nvidia-version"):
    off = "module_blacklist=nvidia,nvidia_modeset,nvidia_drm,nvidia_uvm"
    menu.append((f"Try or install {name} with the basic NVIDIA driver (if the first one shows no picture)", f"{base} {off}"))
menu.append(("Show start messages (to find problems)", " ".join([base, *extra, "systemd.show_status=1"])))
with open("/usr/lib/image-builder/bootc/iso.yaml", "w") as out:
    out.write(f'label: "{label}"\ngrub2:\n  timeout: 5\n  entries:\n')
    for name, line in menu:
        out.write(f'    - name: "{name}"\n      linux: "{line}"\n      initrd: "/images/pxeboot/initrd.img"\n')
PY
cat /usr/lib/image-builder/bootc/iso.yaml

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/tmp/*
