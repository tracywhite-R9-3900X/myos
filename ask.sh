dnf5 -q makecache >/dev/null 2>&1
for p in gvfs-afc gvfs-gphoto2 "liberation-sans-fonts liberation-serif-fonts liberation-mono-fonts" "NetworkManager-openvpn"  exfatprogs usbmuxd ifuse libheif-freeworld; do
  echo "== $p"; dnf5 install --assumeno --setopt=install_weak_deps=False $p 2>&1 | grep -E "^ [A-Za-z0-9]|space needed|will be used|No match|already|Nothing" | cut -c1-110 | head -30
done
rpm -qa | grep -i -E "mtp|gphoto|imobile|usbmux|exfat|dosfs|udisks|ntfs|heif|x265|de265|hevc" | sort
grep -n "MTP_DEVICE\|mtp-probe" /usr/lib/udev/rules.d/*mtp* | tail -5; grep -c . /usr/lib/udev/hwdb.d/*mtp* ; grep -rn -i "46f4" /usr/lib/udev/hwdb.d /usr/lib/udev/rules.d | head -3
ls /usr/share/gvfs/mounts /usr/share/gvfs/remote-volume-monitors
which mkfs.exfat mkfs.vfat mkfs.ntfs mkfs.ext4 sfdisk wipefs parted
gdbus introspect --help >/dev/null 2>&1 && echo gdbus; which udisksctl busctl
sed -n '/action id="org.freedesktop.udisks2.modify-device"/,/<\/defaults>/p' /usr/share/polkit-1/actions/org.freedesktop.UDisks2.policy | grep allow_
sed -n '/action id="org.freedesktop.udisks2.modify-device-system"/,/<\/defaults>/p' /usr/share/polkit-1/actions/org.freedesktop.UDisks2.policy | grep allow_
sed -n '/action id="org.freedesktop.udisks2.open-device"/,/<\/defaults>/p' /usr/share/polkit-1/actions/org.freedesktop.UDisks2.policy | grep allow_
ls /usr/lib64/libheif/ /usr/lib64/libheif/plugins 2>/dev/null; true
