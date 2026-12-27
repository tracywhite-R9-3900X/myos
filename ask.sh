rpm -q udisks2 ntfs-3g vulkan-loader vulkan-tools python3-vdf; strings /usr/libexec/udisks2/udisksd | grep -i -E "^as-user|as-user|windows_names" | head; grep -n "ntfs" /etc/udisks2/mount_options.conf
grep -A12 'id="org.freedesktop.udisks2.filesystem-mount' /usr/share/polkit-1/actions/org.freedesktop.UDisks2.policy | grep -E "action id|allow_" ; ls /usr/share/polkit-1/rules.d /etc/polkit-1/rules.d
ls /usr/lib64/libvulkan.so.1 /usr/share/vulkan/icd.d; python3 -c "import ctypes; print(ctypes.CDLL('libvulkan.so.1'))"
grep -c . /usr/share/selinux/targeted/default/active/modules 2>/dev/null; which busctl udisksctl lsblk
