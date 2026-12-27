rpm -q xfconf; ls -la /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/ 2>/dev/null; rpm -ql xfconf | grep -E "service|xfconfd"; ls /etc/xdg/Thunar; cat /etc/xdg/Thunar/accels.scm 2>/dev/null | head -5
