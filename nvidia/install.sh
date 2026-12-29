#!/usr/bin/env bash
# Adds NVIDIA's driver to the image. Runs inside the image while it is being built.
set -euo pipefail

files=/ctx/nvidia/files key=/ctx/nvidia/keys/ublue-os-driver.der
fail() { echo "$*" >&2; exit 1; }
kernels=(/usr/lib/modules/*/vmlinuz)
((${#kernels[@]} == 1)) || fail "Expected 1 kernel, found ${#kernels[@]}."
kernel=$(basename "$(dirname "${kernels[0]}")")

echo "::group::What the driver package contains"
find /drivers -name '*.rpm' | sort
cat /drivers/kmods/nvidia-vars
echo "::endgroup::"

built_for=$(sed -n 's/^KERNEL_VERSION=//p' /drivers/kmods/nvidia-vars | tr -d '"')
[[ "$built_for" == "$kernel" ]] || fail "The driver is for kernel $built_for, but this image has $kernel."

# Newer drivers also want a package with security rules (SELinux) that Universal Blue does not include.
# Take only that one from the driver's maker (negativo17), and only if it is signed with the same key
# as the driver files we already trust.
options=() names=(mokutil)
if rpm -qp --requires /drivers/nvidia/nvidia-kmod-common-*.rpm 2>/dev/null | grep nvidia-driver-selinux; then
    mkdir -p /tmp/maker/keys
    (cd /tmp/maker && rpm2cpio /drivers/ublue-os/ublue-os-nvidia-addons-*.rpm | cpio -idm --quiet)
    repo=/tmp/maker/etc/yum.repos.d/negativo17-fedora-nvidia.repo
    id=$(sed -n 's/^\[\(.*\)\]$/\1/p' "$repo" | head -n1)
    key_url=$(sed -n 's/^gpgkey=//p' "$repo" | head -n1)
    [[ -n "$id" && "$key_url" == https://negativo17.org/* ]] || { cat "$repo"; fail "The maker's repo file changed."; }
    curl -fsSL --retry 3 -o /tmp/maker/key "$key_url"
    rpmkeys --dbpath /tmp/maker/keys --import /tmp/maker/key
    for file in /drivers/nvidia/*.rpm; do
        answer=$(rpmkeys --dbpath /tmp/maker/keys --checksig "$file" 2>&1) || fail "$answer"
        [[ "$answer" == *signatures\ OK ]] || fail "The driver files are not signed with the maker's key: $answer"
    done
    echo "The maker's key matches the driver files we trust."
    sed -i "s|^gpgkey=.*|gpgkey=file:///tmp/maker/key|" "$repo"
    cp "$repo" /etc/yum.repos.d/temporary-nvidia.repo
    options=("--setopt=$id.enabled=1" "--setopt=$id.gpgcheck=1" "--setopt=$id.includepkgs=nvidia-driver-selinux")
    names+=(nvidia-driver-selinux)
fi

# Left out: tools for the old X11 desktop.
mapfile -t packages < <(find /drivers/nvidia /drivers/kmods -name '*.rpm' ! -name '*.src.rpm' |
    grep -vE '/(nvidia-settings|nvidia-xconfig|xorg-x11-nvidia|nvidia-libXNVCtrl)-[^/]*$')
# mokutil: lets the owner accept the driver's key when Secure Boot is on.
# dnf5 wants every option before the first package name.
dnf5 -y install --setopt=install_weak_deps=False "${options[@]}" "${names[@]}" "${packages[@]}"
rm -f /etc/yum.repos.d/temporary-nvidia.repo

echo "::group::Files the driver brought"
rpm -qa --qf '%{NAME} %{VERSION} %{ARCH}\n' | grep -i nvidia | sort
for name in $(rpm -qa --qf '%{NAME}\n' | grep -i nvidia | sort -u); do
    rpm -ql "$name" | grep -E '/(modprobe\.d|dracut|udev|systemd|modules-load\.d|kargs|licenses|firmware/nvidia|icd\.d|bin)/' || true
done | sort -u
grep -rs . /usr/lib/modprobe.d/*nvidia* /usr/lib/dracut/dracut.conf.d/*nvidia* /usr/lib/udev/rules.d/*nvidia* || true
echo "::endgroup::"

# --- Checks: a driver that cannot load would leave the owner with a black screen.
driver=$(rpm -q --qf '%{VERSION}\n' nvidia-driver)
signer=$(openssl x509 -inform DER -in "$key" -noout -subject -nameopt multiline | sed -n 's/^ *commonName *= //p')
[[ -n "$signer" ]] || fail "Could not read the signing key."
for module in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
    [[ "$(modinfo -k "$kernel" -F version "$module")" == "$driver" ]] || fail "$module does not match driver $driver."
    [[ "$(modinfo -k "$kernel" -F vermagic "$module")" == "$kernel "* ]] || fail "$module is for another kernel."
    [[ "$(modinfo -k "$kernel" -F signer "$module")" == *"$signer"* ]] || fail "$module is not signed by $signer."
done
echo "Driver $driver fits kernel $kernel and is signed by $signer."
# What games draw with. Older games are 32-bit programs, newer ones 64-bit.
for file in /usr/lib64/libGLX_nvidia.so.0 /usr/lib/libGLX_nvidia.so.0 /usr/share/vulkan/icd.d/nvidia_icd.{x86_64,i686}.json; do
    [[ -e "$file" ]] || fail "Games could not draw: $file is missing."
done
# Which cards get this version is decided by which-graphics. Does NVIDIA's own list still agree?
if grep -qx 'KERNEL_MODULE_TYPE=kernel' /drivers/kmods/nvidia-vars; then cards=nvidia-lts; else cards=nvidia; fi
python3 /ctx/nvidia/check-cards.py "$cards"

cp -a "$files/." /
install -Dm644 "$key" /usr/share/myos/nvidia-key.der
echo "$driver" >/usr/share/myos/nvidia-version
echo "$cards" >/usr/share/myos/graphics-version

# The driver for older cards forgets to close a file for every picture it shows, as soon as a program has used a picture that
# another program left in the card's memory. After 1024 of them the desktop would crash. NVIDIA repaired newer drivers only:
# https://github.com/NVIDIA/egl-wayland/issues/196. Our desktop does that for the small previews of windows, so there it
# takes them through normal memory. Nothing else reads this setting, so apps it starts do not notice.
if [[ "$cards" == nvidia-lts ]]; then
    grep -q QS_DISABLE_DMABUF /usr/lib64/libdux-qt-runtime.so.0 || fail "The desktop has no QS_DISABLE_DMABUF any more."
    mkdir -p /usr/lib/systemd/user/dms.service.d
    printf '[Service]\nEnvironment=QS_DISABLE_DMABUF=1\n' >/usr/lib/systemd/user/dms.service.d/20-older-nvidia.conf
fi

# Load the driver at the very start. If it loads late, the login screen can come up black.
conf=/usr/lib/dracut/dracut.conf.d/99-nvidia.conf
grep -q omit_drivers "$conf" || fail "$conf changed: check how the driver gets loaded at start."
sed -i 's/omit_drivers/force_drivers/' "$conf"
# The basic driver is blocked at start here, so do not pack it and its big firmware files. The
# fallback loads it from the disk later.
echo 'omit_drivers+=" nouveau nova_core nova_drm "' >/usr/lib/dracut/dracut.conf.d/98-myos-no-basic-driver.conf
# Nothing at the start of a home PC comes from the network, so leave out the parts for that: drives on other computers, their
# passwords from a server, 11 MB of drivers for network cards. All of it stays on the disk. Less to read at every start.
echo 'omit_dracutmodules+=" network network-manager net-lib kernel-network-modules nfs nvmf lunmask qemu-net virtiofs clevis clevis-pin-file clevis-pin-null clevis-pin-sss clevis-pin-tang clevis-pin-tpm2 "' \
    >/usr/lib/dracut/dracut.conf.d/97-myos-no-network.conf
# The driver for older cards also brings 100 MB of firmware that only GTX 16 and newer cards load.
# Those have their own version of the OS, so keep it out of the start file. It stays on the disk.
firmware=/usr/lib/firmware/nvidia/$driver
if grep -qx 'KERNEL_MODULE_TYPE=kernel' /drivers/kmods/nvidia-vars && [[ -d "$firmware" ]]; then
    mv "$firmware" /tmp/firmware-aside
fi
# The driver is packed with xz, which is slow to unpack, and this happened at every start. The start file is packed as a whole anyway, with
# something much quicker. So it gets the driver unpacked. On the disk it stays small. The signature is inside and does not change.
modules=/usr/lib/modules/$kernel/extra/nvidia
cp -a "$modules" /tmp/modules-aside
xz -d "$modules"/*.ko.xz
depmod "$kernel"
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$kernel" --reproducible --add ostree --force \
    "/usr/lib/modules/$kernel/initramfs.img"
rm -r "$modules"
mv /tmp/modules-aside "$modules"
depmod "$kernel"
place=$(modinfo -k "$kernel" -F filename nvidia)
[[ "$place" == */"$kernel"/extra/nvidia/nvidia.ko.xz && -s "$place" ]] || fail "The driver is not in its place any more: $place"
if [[ -d /tmp/firmware-aside ]]; then mv /tmp/firmware-aside "$firmware"; fi
chmod 0600 "/usr/lib/modules/$kernel/initramfs.img"
lsinitrd "/usr/lib/modules/$kernel/initramfs.img" >/tmp/start-files
for needed in 'nvidia\.ko$' 'nvidia-drm\.ko$' ostree-prepare-root 'btrfs'; do
    grep -q "$needed" /tmp/start-files || fail "$needed is missing from the start files."
done
if grep -q NetworkManager /tmp/start-files; then fail "The parts for the network are still in the start files."; fi
# What a home PC can start from, and what opens a locked drive.
for needed in nvme ahci xhci-hcd usb-storage uas sdhci-pci virtio_blk dm-crypt raid1 systemd-cryptsetup hid-generic; do
    grep -qE "/$needed(\.ko|\$|\.xz| )" /tmp/start-files || grep -qE "/$needed\.ko" "/usr/lib/modules/$kernel/modules.builtin" ||
        fail "$needed is missing from the start files."
done
if grep -qE '/(nouveau|nova_core)\.ko' /tmp/start-files; then fail "The basic driver is still in the start files."; fi
echo "::group::Biggest start files"
grep -h . /usr/lib/dracut/dracut.conf.d/*compress* 2>/dev/null || true
lsinitrd --size "/usr/lib/modules/$kernel/initramfs.img" | awk '$5 > 2000000 {printf "%d MB %s\n", $5 / 1000000, $NF}' | sort -rn | awk '!seen[$0]++' | head -40 || true
echo "::endgroup::"
# During an update three versions share the start partition (1 GB).
size=$(($(stat -c %s "/usr/lib/modules/$kernel/initramfs.img" "/usr/lib/modules/$kernel/vmlinuz" | paste -sd+) ))
echo "Start files: $((size / 1000000)) MB per version."
((size * 3 < 900000000)) || fail "Three versions would not fit on the start partition."

systemctl preset myos-nvidia-fallback.service myos-nvidia-apps.timer nvidia-persistenced.service

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/tmp/*
