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

# Left out: tools for the old X11 desktop, and a background service a desktop does not need.
mapfile -t packages < <(find /drivers/nvidia /drivers/kmods -name '*.rpm' ! -name '*.src.rpm' |
    grep -vE '/(nvidia-settings|nvidia-xconfig|xorg-x11-nvidia|nvidia-libXNVCtrl|nvidia-persistenced)-[^/]*$')
# mokutil: lets the owner accept the driver's key when Secure Boot is on.
dnf5 -y install --setopt=install_weak_deps=False mokutil "${packages[@]}"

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

cp -a "$files/." /
install -Dm644 "$key" /usr/share/myos/nvidia-key.der
echo "$driver" >/usr/share/myos/nvidia-version

# Load the driver at the very start. If it loads late, the login screen can come up black.
conf=/usr/lib/dracut/dracut.conf.d/99-nvidia.conf
grep -q omit_drivers "$conf" || fail "$conf changed: check how the driver gets loaded at start."
sed -i 's/omit_drivers/force_drivers/' "$conf"
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$kernel" --reproducible --add ostree --force \
    "/usr/lib/modules/$kernel/initramfs.img"
chmod 0600 "/usr/lib/modules/$kernel/initramfs.img"
lsinitrd "/usr/lib/modules/$kernel/initramfs.img" >/tmp/start-files
for needed in 'nvidia\.ko' 'nvidia-drm\.ko' ostree-prepare-root 'btrfs'; do
    grep -q "$needed" /tmp/start-files || fail "$needed is missing from the start files."
done
du -h "/usr/lib/modules/$kernel/initramfs.img"

systemctl preset myos-nvidia-fallback.service myos-nvidia-apps.service

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/tmp/*
