ls /usr/share/sounds /usr/share/sounds/* | head -60; which wpctl pw-play pactl nmcli rfkill bluetoothctl ping curl speaker-test canberra-gtk-play aplay
wpctl --help | head -40; rpm -q rpm-ostree wireplumber pipewire-utils NetworkManager bluez iputils
ls /usr/lib/udev/rules.d | grep -i rfkill; ls -la /dev/rfkill; getcap /usr/bin/ping; sysctl net.ipv4.ping_group_range
cat /usr/share/polkit-1/actions/org.freedesktop.NetworkManager.policy | grep -A12 -E 'id="org.freedesktop.NetworkManager.(enable-disable-network|enable-disable-wifi|network-control)"' | grep -E "id=|allow"
ls /usr/share/polkit-1/rules.d /etc/polkit-1/rules.d; systemctl cat bluetooth.service | grep -v "^#" | head -40
ls /usr/lib/NetworkManager/conf.d /etc/NetworkManager/conf.d; grep -rs connectivity /usr/lib/NetworkManager/conf.d
true
