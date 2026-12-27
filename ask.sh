echo "## start"; k=$(ls /usr/lib/modules | head -n 1)
dnf5 -q repoquery --available 'steam-devices*' '*udev-rules*' 'game-devices*' 'xone*' 'joystick*' 'oversteer*' --qf '%{name} %{evr} %{repoid} %{installsize} %{summary}\n' | sort -u
echo "# steam-devices"; d=$(mktemp -d); cd "$d" && dnf5 -q download steam-devices && rpm -qlp ./*.rpm && rpm2cpio ./*.rpm | cpio -idm --quiet && find . -name '*.rules' | xargs tail -n +1
echo "# the kernel's extra package"; dnf5 -q repoquery --available "kernel-modules-extra-$k" --qf '%{evr} %{repoid} %{installsize}\n'; dnf5 -q repoquery --available kernel-core --qf '%{evr} %{repoid}\n'
dnf5 -q repoquery --available -l "kernel-modules-extra-$k" | grep -v '/drivers/input/joystick/' | sed 's|.*/kernel/||' | sort -u
echo "# now install it"; cp /usr/lib/modules/$k/modules.dep /tmp/before; dnf5 -y install --setopt=install_weak_deps=False "kernel-modules-extra-$k" 2>&1 | tail -15; modinfo -k "$k" -n xpad; for a in usb:v045Ep02EAd0408dcFFdscFFdpFFicFFisc47ip D0in00 usb:v045Ep028Ed0114dcFFdscFFdpFFicFFisc5Dip01in00 usb:v2DC8p3106d0114dcFFdscFFdpFFicFFisc5Dip01in00 usb:v046DpC21Dd0114dcFFdscFFdpFFicFFisc5Dip01in00; do echo "$a: $(modprobe -S "$k" -R "$a" 2>&1)"; done
modinfo -k "$k" -F alias hid-logitech | grep -i -E "C29B|C24F" ; ls -la /dev/uinput; grep -rn uinput /usr/lib/udev/rules.d /usr/lib/modules-load.d | head
rm -rf /usr/lib/firmware/zd1211; echo "# end"
