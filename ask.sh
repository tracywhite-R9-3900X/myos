dnf -q install --assumeno --setopt=install_weak_deps=False NetworkManager-openvpn 2>&1 | tail -30
rpm -qa | grep -i -E "NetworkManager|openvpn|wireguard|openconnect|libnma" | sort
ls /usr/lib/NetworkManager/VPN /etc/NetworkManager/VPN 2>/dev/null
grep -i -E "ovpn|wireguard" /usr/share/mime/packages/*.xml | head
