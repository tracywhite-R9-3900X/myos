#!/usr/bin/env bash
# Turns the OS image into one that runs from an ISO. Runs inside the image while it is being built.
# The method is image-builder's "generic-iso", which Bazzite uses too.
set -euo pipefail
[[ "$REPO" =~ ^ghcr\.io/[a-z0-9./_-]+$ ]] || { echo "A strange place to get updates from: $REPO" >&2; exit 1; }
versions=(latest nvidia nvidia-lts)
[[ -x /usr/libexec/myos/which-graphics ]] || { echo "This version of the OS cannot tell graphics cards apart yet." >&2; exit 1; }

# --- NVIDIA's drivers, for trying it at full speed. First, while this is still exactly the normal version.
for version in nvidia nvidia-lts; do
    [[ "$(ls /usr/lib/modules)" == "$(ls "/versions/$version/usr/lib/modules")" ]] ||
        { echo "$version has another kernel than the normal version. Make new NVIDIA versions first." >&2; exit 1; }
    python3 /ctx/live/collect-drivers.py "/versions/$version" "/usr/share/myos/live/graphics/$version"
    [[ -n "$(find "/usr/share/myos/live/graphics/$version/usr/lib/modules" -name 'nvidia-drm.ko*')" ]] ||
        { echo "The driver of $version did not arrive." >&2; exit 1; }
done
# If that driver does not start, the basic one takes over. The same way as in an installed NVIDIA version.
install -Dm755 /ctx/nvidia/usr/libexec/myos/nvidia-fallback /usr/libexec/myos/nvidia-fallback
install -Dm644 /ctx/nvidia/usr/lib/systemd/system/myos-nvidia-fallback.service /usr/lib/systemd/system/myos-nvidia-fallback.service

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
# No NVIDIA driver in the start files: myos-live-graphics picks the right one a moment later.
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$kernel" --reproducible --add dmsquash-live --force \
    --omit-drivers "nouveau nova_core nova_drm" "/usr/lib/modules/$kernel/initramfs.img"
lsinitrd "/usr/lib/modules/$kernel/initramfs.img" >/tmp/start-files
grep -q dmsquash-live-root /tmp/start-files || { echo "The start files cannot start from an ISO." >&2; exit 1; }
grep -q modprobe.d/myos-live.conf /tmp/start-files || { echo "Starting from Ventoy would say FATAL." >&2; exit 1; }
if grep -qE '/(nouveau|nova_core)\.ko' /tmp/start-files; then echo "The basic NVIDIA driver would load too early." >&2; exit 1; fi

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
    libblockdev-dm udisks2-btrfs fuse-overlayfs ntfsprogs
# What room.py makes other systems smaller with.
for tool in ntfsresize ntfscat ntfsls resize2fs e2fsck dumpe2fs btrfs sfdisk partx; do command -v "$tool" >/dev/null || { echo "$tool is missing" >&2; exit 1; }; done
mkdir -p /var/lib/rpm-state
# It shows the name in this file, and picks our settings (live/files/etc/anaconda) by VARIANT_ID.
. /usr/lib/os-release
rm -f /etc/system-release
echo "$NAME release $VERSION_ID (alpha)" >/etc/system-release
sed -i '/^VARIANT_ID=/d' /usr/lib/os-release
echo 'VARIANT_ID=myos' >>/usr/lib/os-release
cat >>/usr/share/anaconda/interactive-defaults.ks <<KS

bootc --source-imgref=containers-storage:$REPO:latest --target-imgref=$REPO:latest
network --hostname=$DEFAULT_HOSTNAME
%post --nochroot
# What live-install remembered from before. In front of the next one, which gives it its security label.
if [ -d /run/myos/before ]; then
    mkdir -p "\${ANA_INSTALL_PATH:-/mnt/sysroot}/var/lib/myos"
    cp -r /run/myos/before "\${ANA_INSTALL_PATH:-/mnt/sysroot}/var/lib/myos/"
fi
%end
%post --erroronfail
# The installer lists / as a drive to mount again at every start. That cannot work on this kind of system, so
# a service failed every time. Newer installers leave the line out by themselves.
sed -i -E '/^[^#[:space:]]+[[:space:]]+\/[[:space:]]/d' /etc/fstab
# With a Greek or Russian keyboard alone, no address can be typed. Never a reason to stop an installation that went well.
/usr/bin/python3 -I /usr/share/myos/my-account.py installed || true
# Files made while installing have no valid security label, and then the system may not read its own keyboard
# setting. The installer runs restorecon, but in here that thinks SELinux is off and quits without a word.
setfiles -F /etc/selinux/targeted/contexts/files/file_contexts /etc /var
%end
# The last thing the installer does, and only when all went well. live-install looks for it.
%post --nochroot --erroronfail
touch /run/myos/installed
%end
KS
# What gets installed is in here too, so installing also works without internet. Its files are the same as the
# ones this system runs from, and the ISO keeps equal files only once. live-install picks one of the versions.
echo "$REPO" >/usr/share/myos/live/repo
# Stacking layers on a system that is itself a stack only works with fuse-overlayfs.
cat >/etc/containers/storage.conf <<'CONF'
[storage]
driver = "overlay"
runroot = "/run/containers/storage"
graphroot = "/var/lib/containers/storage"
[storage.options.overlay]
mount_program = "/usr/bin/fuse-overlayfs"
CONF
for version in "${versions[@]}"; do
    podman --storage-opt additionalimagestore=/usr/lib/containers/storage \
        --storage-opt overlay.mount_program=/usr/bin/fuse-overlayfs save --format oci-archive "$REPO:$version" | podman load -q
    podman image exists "$REPO:$version" || { echo "$version did not arrive." >&2; exit 1; }
done
# A layer can say "this file is gone" with a special file. The ISO builder cannot copy those. See live.yml.
gone=$(find /var/lib/containers/storage/overlay -type c | head -n 5)
[[ -z "$gone" ]] || { printf 'These versions were not repacked:\n%s\n' "$gone" >&2; exit 1; }
[[ "$(podman info --format '{{.Store.GraphDriverName}}')" == overlay ]] || { echo "Every layer would be a full copy." >&2; exit 1; }
du -sh /var/lib/containers/storage
# The installer works in /mnt, which is a link here.
rm /mnt && mkdir /mnt
cp /usr/share/myos/welcome/{PushButton.qml,Slide.qml,LongPage.qml,*.js} /usr/share/myos/live/
sed -i "s/@NAME@/$NAME/" /usr/share/applications/org.myos.install.desktop

# Trying it must not change the clock in the PC. Windows would show a wrong time afterwards.
grep -q '^rtcsync' /etc/chrony.conf
sed -i '/^rtcsync/d' /etc/chrony.conf

# These belong to an installed system.
for unit in myos-auto-update.timer myos-update-apps.timer bootloader-update.service bootc-fetch-apply-updates.service \
    greenboot-healthcheck.service greenboot-set-rollback-trigger.service myos-windows-start.service; do
    systemctl mask "$unit"
done
systemctl enable myos-live-space.service myos-live-graphics.service myos-nvidia-fallback.service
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
menu.append(("The same with the basic NVIDIA driver (if the first one shows no picture)", " ".join([base, *extra, "myos.graphics=basic"])))
menu.append(("Show start messages (to find problems)", " ".join([base, *extra, "systemd.show_status=1"])))
with open("/usr/lib/image-builder/bootc/iso.yaml", "w") as out:
    out.write(f'label: "{label}"\ngrub2:\n  timeout: 5\n  entries:\n')
    for name, line in menu:
        out.write(f'    - name: "{name}"\n      linux: "{line}"\n      initrd: "/images/pxeboot/initrd.img"\n')
PY
cat /usr/lib/image-builder/bootc/iso.yaml

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/tmp/*
