rpm -qa | grep -i -E "tumbler|heif|avif|webp|gdk-pixbuf|glycin|raw|ffmpegthumb|poppler" | sort
ls /usr/share/thumbnailers /usr/lib64/tumbler-1/plugins 2>/dev/null; cat /etc/xdg/tumbler/tumbler.rc 2>/dev/null | grep -E "^\[|Disabled|MaxFile" | head -60
ls /usr/lib64/gdk-pixbuf-2.0/2.10.0/loaders /usr/share/glycin-loaders/2+/conf.d 2>/dev/null; gdk-pixbuf-query-loaders 2>/dev/null | grep -i mime -A0; gdk-pixbuf-query-loaders | grep '"image/' | tr -d '"' | tr '\n' ' '
which ffmpeg ffprobe heif-thumbnailer 2>&1; cat /usr/share/thumbnailers/*.thumbnailer | head -60
