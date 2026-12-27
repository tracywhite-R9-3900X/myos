which update-desktop-database; rpm -q desktop-file-utils shared-mime-info
grep -E "wordprocessingml.document|epub|zip=|x-ms-shortcut|calendar" /usr/share/applications/mimeinfo.cache
grep -c . /usr/share/applications/mimeinfo.cache; ls -la --time-style=full-iso /usr/share/applications/mimeinfo.cache
cp -r /usr/share/applications /tmp/a; update-desktop-database /tmp/a; diff /usr/share/applications/mimeinfo.cache /tmp/a/mimeinfo.cache
grep -l "MimeType" /usr/share/applications/*.desktop
ls /usr/share/mime/packages; true
