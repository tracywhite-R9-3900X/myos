for c in magick convert ffmpeg gst-launch-1.0 gdk-pixbuf-thumbnailer pngtopnm djpeg rsvg-convert vipsthumbnail matugen vips gjs qml6 grim cwebp dcraw heif-convert loupe gimp glycin-thumbnailer; do command -v $c; done
python3 -c "import gi; gi.require_version('GdkPixbuf','2.0'); from gi.repository import GdkPixbuf; print('pixbuf from python ok', [f.get_name() for f in GdkPixbuf.Pixbuf.get_formats() if f.is_writable()])"
python3 -c "import PIL; print('PIL', PIL.__version__)"
python3 -c "import cairo; print('cairo')"
rpm -q python3-gobject-base python3-gobject gdk-pixbuf2
dms screenshot --help | head -60
