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
for file in "/usr/lib64/dri/nouveau_dri.so" "/usr/share/vulkan/icd.d/nouveau_icd.*.json"; do
    compgen -G "$file" >/dev/null || { echo "Missing for older NVIDIA cards: $file" >&2; missing=1; }
done

exit "$missing"
