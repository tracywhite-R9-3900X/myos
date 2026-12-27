dnf5 -q makecache >/dev/null 2>&1
for p in ffmpegthumbnailer baobab NetworkManager-openvpn "liberation-sans-fonts liberation-serif-fonts liberation-mono-fonts" "google-carlito-fonts google-crosextra-caladea-fonts" default-fonts-core-serif fprintd-pam gnome-disk-utility wf-recorder gparted "tumbler-gst-thumbnailer gstreamer1-plugin-libav" gst-thumbnailers glycin-thumbnailer heif-pixbuf-loader webp-pixbuf-loader avif-pixbuf-loader; do
  echo "== $p"; dnf5 install --assumeno --setopt=install_weak_deps=False $p 2>&1 | grep -E "^ [A-Za-z0-9]|space needed|will be used|No match|already|Nothing" | cut -c1-110 | head -30
done
fc-match "Arial"; fc-match "Times New Roman"; fc-match "Calibri"; fc-match serif; fc-match "Courier New"
rpm -qa | grep -i -E "libav|ffmpeg|gstreamer|gdk-pixbuf|glycin|heif|webp|avif" | sort
ls /usr/lib/NetworkManager/VPN /usr/lib64/NetworkManager/*/ 2>/dev/null; cat /usr/share/thumbnailers/*
du -sh /usr; true
