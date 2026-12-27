# thunar menus
cat /etc/xdg/Thunar/uca.xml | head -40; ls /usr/libexec/thunar-archive-plugin; ls /usr/share/thumbnailers; ls /etc/skel -A; rpm -q thunar tumbler thunar-volman exo xdg-user-dirs; rpm -ql thunar | grep -i -E "sendto|uca" ; fc-list | wc -l; ls /usr/share/thunar/sendto 2>/dev/null; ls /usr/share/Thunar/sendto 2>/dev/null
