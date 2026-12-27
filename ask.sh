#!/bin/bash
# version: latest
ls -la /usr/share/quickshell/dms /usr/share/quickshell 2>/dev/null | head -20
find / -xdev -name "SharedSettingsSpec.js" 2>/dev/null; find / -xdev -name SettingsSpec.js 2>/dev/null
rpm -q Thunar gtk3 xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome xdg-desktop-portal-wlr dbus-broker flatpak bubblewrap
cat /usr/share/xdg-desktop-portal/*.conf /etc/xdg-desktop-portal/*.conf 2>/dev/null
strings -a /usr/bin/thunar | grep -i -E "drag-mode|uri_targets|text/uri-list|vnd.portal" | head
ls /usr/share/thumbnailers /usr/lib64/tumbler-1/plugins 2>/dev/null; rpm -qa | grep -i -E "gstreamer|avcodec|ffmpeg" 
fc-match Calibri; fc-match Cambria; fc-match Arial; fc-match "Times New Roman"; fc-match "Courier New"; fc-match "Segoe UI"; fc-match "Comic Sans MS"
ls /usr/lib/systemd/user/xdg-desktop-portal*; systemd-analyze --version | head -1
