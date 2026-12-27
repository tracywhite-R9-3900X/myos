# version: nvidia
rpm -qa | grep -i nvidia | sort; ls /usr/lib/systemd/system | grep -i nvidia; ls -d /usr/lib/systemd/system/*nvidia*.d /usr/lib/systemd/system/systemd-*.d 2>/dev/null; cat /usr/lib/systemd/system/systemd-{suspend,hibernate,homed}.service.d/* 2>/dev/null
for u in nvidia-suspend nvidia-resume nvidia-hibernate nvidia-suspend-then-hibernate nvidia-persistenced nvidia-powerd; do printf '%s ' $u; systemctl is-enabled $u.service; done
grep -rs . /usr/lib/modprobe.d/*nvidia* /etc/modprobe.d/*nvidia* /usr/lib/bootc/kargs.d/*; ls /usr/lib/systemd/system-sleep; grep -rs -i nvidia /usr/lib/systemd/system-preset
cat /usr/lib/systemd/system/nvidia-suspend.service; modinfo -k "$(ls /usr/lib/modules)" nvidia | grep -i -E "suspend|preserve|version"
ls /usr/share/doc/nvidia* /usr/share/licenses/nvidia* 2>/dev/null | head; systemctl --version | head -1
