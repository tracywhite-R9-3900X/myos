echo "## start"
dnf5 -y install --setopt=install_weak_deps=False alsa-utils gvfs-fuse pipewire-utils 2>&1 | grep -E "Installing|x86_64|noarch|extra" | head -20
echo "# alsa-utils"; rpm -ql alsa-utils | grep -v -E "/man/|/doc/|/usr/share/(alsa|sounds)|locale"; cat /usr/lib/udev/rules.d/90-alsa-restore.rules; systemctl cat alsa-restore.service alsa-state.service 2>/dev/null; ls /usr/lib/systemd/system/*.wants | grep -i alsa
echo "# enabled things by gvfs-fuse"; rpm -ql gvfs-fuse
echo "# programs that settings or menus call and that are not here"
cd /usr/share/quickshell/dms 2>/dev/null || cd "$(dirname "$(find /usr -name shell.qml -path '*dms*' | head -n 1)")"; pwd
grep -rhoE 'command -v [a-zA-Z0-9_.+-]+|which [a-zA-Z0-9_.+-]+' --include=*.qml --include=*.sh . | awk '{print $NF}' | sort -u | while read -r c; do command -v "$c" >/dev/null || echo -n "$c "; done; echo
echo "# first word of every command list"
grep -rhoE '(command|execDetached|Proc\.runCommand)[^[]{0,60}\[ *"[a-zA-Z0-9_./+-]+"' --include=*.qml . | grep -oE '"[^"]+"$' | tr -d '"' | sort | uniq -c | sort -rn | while read -r n c; do command -v "$c" >/dev/null || echo -n "$c($n) "; done; echo
echo "# apps of ours in the menu, with a program that is not here"
for f in /usr/share/applications/*.desktop; do e=$(sed -n 's/^Exec=//p' "$f" | head -n 1 | awk '{print $1}' | tr -d '"'); [ -z "$e" ] || command -v "$e" >/dev/null || echo "$f: $e"; done
