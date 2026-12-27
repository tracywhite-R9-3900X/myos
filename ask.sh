grep MimeType /usr/share/applications/org.gnome.FileRoller.desktop | tr ';' '\n' | grep -i -E "7z|rar|zstd|xz|iso|cab"; ldd /usr/bin/file-roller | grep archive; rpm -qa | grep -i -E "7z|unar|unrar|libarchive|cpio"; which bsdtar 7z 7za unzip zip unar
flatpak update --appstream flathub 2>&1 | tail -1
zcat /var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz >/tmp/a.xml
python3 -I - <<'PY'
import re
t=open("/tmp/a.xml").read(); want="org.libreoffice.LibreOffice org.onlyoffice.desktopeditors org.gimp.GIMP org.kde.krita com.github.johnfactotum.Foliate org.mozilla.Thunderbird org.mozilla.thunderbird net.thunderbird.Thunderbird de.haeckerfelix.Fragments org.qbittorrent.qBittorrent com.transmissionbt.Transmission org.blender.Blender org.inkscape.Inkscape org.audacityteam.Audacity org.videolan.VLC org.gnome.Papers org.freecad.FreeCAD com.calibre_ebook.calibre org.kde.okular org.gnome.Geary com.prusa3d.PrusaSlicer com.valvesoftware.Steam io.missioncenter.MissionCenter com.discordapp.Discord io.github.CyberTimon.RapidRAW org.darktable.Darktable org.gnome.Calendar org.gnome.font-viewer com.obsproject.Studio org.kde.kdenlive org.gnome.Snapshot".split()
for c in re.findall(r'<component .*?</component>',t,re.S):
    b=re.search(r'<bundle type="flatpak"[^>]*>app/([^/]*)/',c)
    if b and b[1] in want:
        m=re.findall(r'<mediatype>(.*?)</mediatype>',c); print(b[1],"verified" if 'verified">true' in c else "NOT", re.search(r'<name>(.*?)</name>',c)[1], len(m), " ".join(x for x in m if re.search("officedocument|msword|psd|photoshop|epub|torrent|calendar|rfc822|rtf|ms-",x))[:900])
PY
flatpak remote-info flathub org.libreoffice.LibreOffice | grep -i size
cd /tmp; for x in docx xlsx pptx doc xls ppt odt rtf psd xcf epub mobi torrent eml ics ttf blend stl 7z rar iso csv md log json ini cfg yaml py bat reg lnk url sh; do echo "x$RANDOM" >f.$x; printf '%s=%s ' $x "$(gio info -a standard::content-type f.$x | sed -n 's/.*content-type: //p')"; done; echo
flatpak remote-info --show-metadata flathub org.gnome.TextEditor | head -5
