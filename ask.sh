# version: nvidia-lts
rpm -qa | grep -i nvidia | sort; ls /usr/lib/systemd/system | grep -i nvidia
for u in nvidia-suspend nvidia-resume nvidia-hibernate nvidia-suspend-then-hibernate; do printf '%s ' $u; systemctl is-enabled $u.service; done
grep -rhs . /usr/lib/modprobe.d/*nvidia* | grep -v '^#'; ls -d /usr/lib/systemd/system/systemd-{suspend,hibernate}*.d; cat /usr/lib/systemd/system/systemd-suspend.service.d/*; ls /usr/lib/systemd/system-sleep; cat /usr/lib/systemd/system/nvidia-suspend.service; cat /usr/lib/systemd/system-preset/*nvidia*
modinfo -k "$(ls /usr/lib/modules)" nvidia | grep -i -E "suspend|preserve|version|license"; rpm -q --changelog $(rpm -qa | grep -E "^nvidia-(driver|kmod-common)") | grep -i -E "suspend|notifier" | head
true
