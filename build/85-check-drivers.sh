#!/usr/bin/env bash
# Stop the build if a driver we promise is missing, so an update can never take away someone's Wi-Fi.
set -euo pipefail

kernels=(/usr/lib/modules/*/vmlinuz)
kernel=$(basename "$(dirname "${kernels[0]}")")
missing=0

need() { # driver, firmware file names...
    local driver=$1 file; shift
    modinfo -k "$kernel" "$driver" >/dev/null 2>&1 || { echo "Missing driver: $driver" >&2; missing=1; }
    for file in "$@"; do
        compgen -G "/usr/lib/firmware/$file*" >/dev/null || { echo "Missing firmware: $file" >&2; missing=1; }
    done
}

# UGREEN AX900 USB stick with the Realtek RTL8851BU chip (Wi-Fi, then Bluetooth)
need rtw89_8851bu rtw89/rtw8851b_fw
need btusb rtl_bt/rtl8851bu_fw rtl_bt/rtl8851bu_config

# The open driver for NVIDIA cards that are too old for NVIDIA's own one, and for starting from the ISO
need nouveau nvidia/gm204 nvidia/gp102 nvidia/tu102 nvidia/ga102
[[ -e /usr/lib64/dri/nouveau_dri.so ]] || { echo "Missing for older NVIDIA cards: nouveau_dri.so" >&2; missing=1; }

# What Windows games draw with (Vulkan), for each maker's cards. Older games are 32-bit programs, newer ones 64-bit.
for kind in x86_64 i686; do
    for card in radeon intel intel_hasvk nouveau; do
        file=/usr/share/vulkan/icd.d/${card}_icd.$kind.json
        [[ -s "$file" ]] || { echo "Missing, so games cannot draw: $file" >&2; missing=1; }
    done
done

# Wi-Fi in older laptops and some sound cards
need iwlwifi iwlwifi-6000g2a iwlwifi-1000 iwlwifi-7260 iwlwifi-cc-a0
need iwl4965 iwlwifi-4965
need snd-hda-codec-ca0132 ctefx.bin ctefx-desktop.bin

# Controllers: Xbox and the many that pretend to be one, PlayStation, Switch, Logitech wheels
for driver in xpad hid-playstation hid-sony hid-nintendo hid-steam hid-logitech; do need "$driver"; done
found=$(modprobe -S "$kernel" -R 'usb:v045Ep028Ed0114dcFFdscFFdpFFicFFisc5Dip01in00' || true)
[[ "$found" == xpad ]] || { echo "Nothing starts the driver when an Xbox controller is plugged in" >&2; missing=1; }

exit "$missing"
