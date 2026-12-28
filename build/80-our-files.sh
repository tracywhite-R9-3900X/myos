#!/usr/bin/env bash
# Our settings go on last so they win over the packages' defaults.
set -euo pipefail

cp -a /ctx/system_files/. /

# From here on, this PC refuses versions of the OS that are not signed with one of our keys. bootc reads the same rules as podman.
if compgen -G '/usr/share/myos/keys/*.pub' >/dev/null; then
    /ctx/signing/trust.sh /usr/share/myos/keys
    jq -e --arg name "$(</usr/share/myos/keys/repository)" '.transports.docker[$name][0].type == "sigstoreSigned"' /etc/containers/policy.json
fi

# One rule more for SELinux, so that windows from the Arch box can open. The file says why.
semodule --noreload --install /usr/share/myos/selinux/myos-box.cil
[[ "$(semodule --list-modules)" == *myos-box* ]]

# Where apps come from. Checked for the signing key so a broken download cannot slip through.
install -d /etc/flatpak/remotes.d
curl -fsSL --retry 3 -o /etc/flatpak/remotes.d/flathub.flatpakrepo \
    https://dl.flathub.org/repo/flathub.flatpakrepo
grep -q '^GPGKey=' /etc/flatpak/remotes.d/flathub.flatpakrepo

# A broken desktop config must fail the build, not the user's login.
niri --version
HOME=/etc/skel niri validate -c /etc/skel/.config/niri/config.kdl
# The list of shortcuts in other languages. The desktop takes the right one at login (libexec/myos/screenshot-folder).
python3 -I /ctx/build/shortcuts-in-languages.py /usr/share/myos/words.txt /usr/share/myos/niri
for language in pt es fr de; do
    echo "include \"/usr/share/myos/niri/shortcuts-$language.kdl\"" >/etc/skel/.config/niri/myos-words.kdl
    HOME=/etc/skel niri validate -c /etc/skel/.config/niri/config.kdl
done
rm /etc/skel/.config/niri/myos-words.kdl

# The name people see, from the file NAME. ID stays "fedora" for now: the installer builder looks it up.
name=$(</ctx/NAME)
[[ "$name" =~ ^[A-Za-z][A-Za-z\ ]*$ ]] || { echo "NAME must be plain letters." >&2; exit 1; }
sed -i -e "s/^NAME=.*/NAME=\"$name\"/" -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"$name (alpha)\"/" /usr/lib/os-release
# The name of a new PC. It shows in the terminal and on the network, and was "fedora".
pc_name=$(tr 'A-Z ' 'a-z-' <<<"$name")
sed -i '/^DEFAULT_HOSTNAME=/d' /usr/lib/os-release
echo "DEFAULT_HOSTNAME=\"$pc_name\"" >>/usr/lib/os-release
cat /usr/lib/os-release

# The "what changed" list must be readable, or people would silently stop getting it.
grep -qE '^[0-9]+ .' /usr/share/myos/whats-new

# The desktop carries its own files inside its program and unpacks them into memory at every login (54 MB).
# Unpack them once, here, and let it use them from the drive. See dms.service.d/10-myos.conf.
# They go into one file that is opened like a drive (run-myos-desktop.mount), because every file of the system itself
# has the date 1970. The desktop does not trust that date and kept a copy of every file in memory, another 17 MB.
unpacked=$(mktemp -d); chown nobody: "$unpacked"
setpriv --reuid=nobody --regid=nobody --clear-groups env XDG_RUNTIME_DIR="$unpacked" HOME="$unpacked" timeout 60 dms doctor >/dev/null 2>&1 || true
shell_files=("$unpacked"/dms-shell/*/shell.qml)
[[ ${#shell_files[@]} == 1 && -f "${shell_files[0]}" ]] || { echo "The desktop did not unpack its files." >&2; exit 1; }
shell=$(dirname "${shell_files[0]}")
# The login screen does the same. It unpacks its files, and then stops here, because "none" is not a desktop.
mkdir "$unpacked/login"; chown nobody: "$unpacked/login"
setpriv --reuid=nobody --regid=nobody --clear-groups env XDG_RUNTIME_DIR="$unpacked" HOME="$unpacked" timeout 60 \
    dms-greeter --command none --cache-dir "$unpacked/login" >/dev/null 2>&1 || true
login_files=("$unpacked"/login/.cache/dms-greeter-shell/*/shell.qml)
[[ ${#login_files[@]} == 1 && -f "${login_files[0]}" ]] || { echo "The login screen did not unpack its files." >&2; exit 1; }
mv "$(dirname "${login_files[0]}")" "$shell/login-screen" # used by libexec/myos/login-screen
# Their Portuguese is the one of Brazil. This adds the one of Portugal.
for texts in "$shell"/{,login-screen/}{,DCommon/}translations/poexports; do
    python3 -I /ctx/build/portuguese.py "$texts"
done
# What they did not translate yet
python3 -I /ctx/build/missing-words.py "$shell"
# Pages and words that do not fit here
python3 -I /ctx/build/desktop-changes.py "$shell" /ctx/build
# Only there when the file could be opened. Otherwise the desktop does what it always did, and still starts.
echo "DMS_SHELL_DIR=/run/myos/desktop" >"$shell/myos.env"
chmod -R u=rwX,go=rX "$shell"; find "$shell" -exec touch -h {} +
dnf5 -y install --setopt=install_weak_deps=False erofs-utils
# The same files must give the same packed file, or every update would bring it again. So the date comes from what is in
# them: a real one, and another one after every change, because the desktop keeps prepared copies by date.
date=$((1600000000 + 0x$(cd "$shell" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | head -c 7) / 2))
mkfs.erofs --all-root --quiet -T"$date" -U 6d796f73-6465-736b-746f-700000000000 -zlz4hc /usr/share/myos/desktop.erofs "$shell"
dnf5 -y remove erofs-utils
rm -rf "$unpacked"

# Older apps, like the file manager, take their colours from a theme. The desktop only looks after it when this one is
# the default, and colours a copy in the home folder: see its scripts/gtk.sh, which also explains the file .dms-copy.
# Apps show a button to make their window big, next to the one that closes it. As they come, they only show the second.
printf '%s\n' '[org.gnome.desktop.interface]' "gtk-theme='adw-gtk3-dark'" "color-scheme='prefer-dark'" \
    '[org.gnome.desktop.wm.preferences]' "button-layout='appmenu:maximize,close'" \
    >/usr/share/glib-2.0/schemas/zz_myos.gschema.override
glib-compile-schemas --strict /usr/share/glib-2.0/schemas
mkdir -p /etc/skel/.local/share/themes
for theme in adw-gtk3 adw-gtk3-dark; do
    from=/usr/share/themes/$theme to=/etc/skel/.local/share/themes/$theme
    # The file manager paints the first of these behind a selected file. It was the full accent colour, but the theme's text is
    # made for a pale one, so the name of a selected file was light on light.
    for file in "$from"/gtk-3.0/gtk*.css; do
        printf '%s\n' '@define-color theme_selected_bg_color mix(@view_bg_color, @accent_bg_color, 0.35);' \
            '@define-color theme_selected_fg_color @view_fg_color;' >>"$file"
    done
    cp -RL "$from" "$to"
    printf 'src=%s\nsha256=%s\n' "$from" "$(sha256sum <"$from/gtk-3.0/gtk.css" | cut -d' ' -f1)" >"$to/.dms-copy"
done
# The desktop only does so when this file mentions the name of its colours.
mkdir -p /etc/skel/.config/gtk-3.0
echo '/* The desktop puts its colours (dank-colors.css) into the theme adw-gtk3. Your own rules can go below. */' \
    >/etc/skel/.config/gtk-3.0/gtk.css
du -sh /etc/skel/.local/share/themes

# Entries of the app menu that do nothing here: helpers of the terminal, settings of a desktop we do not have, and
# settings that only open when the file manager already runs (they are in its own menu, under Edit).
for entry in foot-server footclient panel-preferences thunar-settings; do
    file=/usr/share/applications/$entry.desktop
    sed -i -e '/^NoDisplay=/d' -e '/^\[Desktop Entry\]/a NoDisplay=true' "$file"
    grep -qx NoDisplay=true "$file"
done
# The right-click menu of the file manager. Its own "Open Terminal Here" asked a program that only comes with another desktop.
test -e /etc/xdg/Thunar/uca.xml # or it reads them from another place now
# Its own "Set as wallpaper" does nothing here: it only knows two other desktops. Ours is in file-menu.py.
rm /usr/lib64/thunarx-3/thunar-wallpaper-plugin.so
# "Send to: Mail Recipient" starts a mail program through a part of Xfce that is not here, so it could only show an error.
rm /usr/share/Thunar/sendto/thunar-sendto-email.desktop
# The cities of "Password, time zone and keyboard"
python3 -I /ctx/build/places.py /usr/share/myos/places.json
python3 -I /ctx/build/file-menu.py /usr/share/myos/words.txt /etc/xdg/Thunar/uca.xml
# Our lines in the app menu and in Settings, in the other languages. The desktop reads them in this form.
more=/etc/xdg/quickshell/dms-plugins/myosLook
mkdir -p "$more/translations"
for language in pt es fr de; do
    LANG=$language MYOS_WORDS_FILE=/usr/share/myos/words.txt /usr/libexec/myos/words list |
        jq --rawfile menu "$more/Look.qml" --rawfile page <(cat /ctx/build/settings-*.qml /ctx/build/desktop-changes.py) 'with_entries(select(.key as $text | $menu + $page | contains("trFor(\"myosLook\", \"\($text)\")")) | .value = {(.key): .value})' >"$more/translations/$language.json"
    jq -e 'length == 11' "$more/translations/$language.json"
done

# The terminal: letters of a normal size, some room around them, and the colours of the desktop, which writes them into
# that file at every login. Its title bar would have the colour of the text: white, on a dark desktop.
conf=/etc/xdg/foot/foot.ini
sed -i '1i title=Terminal\nfont=monospace:size=11\npad=10x8\ninclude=~/.config/foot/dank-colors.ini\n' "$conf"
printf '\n[scrollback]\nlines=10000\n\n[csd]\ncolor=ff1b1930\nbutton-color=ffe7e3f5\n' >>"$conf"
HOME=/etc/skel foot --check-config --config="$conf"

# Names and icons that say what a program is for. The old name can still be searched for.
entry() { # file, name, icon, words to find it with
    local file=/usr/share/applications/$1.desktop old
    old=$(grep -m1 '^Name=' "$file"); old=${old#Name=}
    awk -v name="$2" -v icon="$3" -v words="$4;$old;" '
        /^\[/ { main = ($0 == "[Desktop Entry]"); if (main) { print; print "Name=" name; print "Icon=" icon; print "Keywords=" words; next } }
        main && /^(Name|Icon|Keywords)=/ { next }
        { print }' "$file" >"$file.new"
    cat "$file.new" >"$file"; rm "$file.new"
    grep -qx "Name=$2" "$file"
}
entry foot Terminal org.myos.terminal "shell;prompt;command;commandline;console;bash;cmd;powershell"
entry thunar Files org.myos.files "file;manager;explorer;folders;documents;browse;my computer;this pc;recycle bin;trash"
entry thunar-bulk-rename "Rename many files" org.myos.files "bulk;batch"
entry org.gnome.FileRoller Archives org.gnome.FileRoller "zip;rar;7z;tar;unpack;extract;compress"
# The same in other languages, for these and our own entries. The English words to find a program with stay too.
python3 -I /ctx/build/entries-in-languages.py /usr/share/myos/words.txt /usr/share/applications/{org.myos.*,myos-*,foot,thunar,thunar-bulk-rename,org.gnome.FileRoller}.desktop
grep -qx 'Name\[pt\]=Ficheiros' /usr/share/applications/thunar.desktop
# Programs look for icons in this list. Without a new one, ours would not be in it.
gtk-update-icon-cache -q -f /usr/share/icons/hicolor
# An entry without a picture shows as a letter in the app menu.
for file in /usr/share/applications/*.desktop; do
    ! grep -q '^NoDisplay=true' "$file" || continue
    icon=$(sed -n 's/^Icon=//p' "$file" | head -n 1)
    [[ -f "$icon" || -n "$(find /usr/share/icons/{hicolor,Adwaita} /usr/share/pixmaps -name "$icon.*" -print -quit)" ]] ||
        { echo "$file has no picture: $icon" >&2; exit 1; }
done

# The print service stops after a minute without work, but only with these settings. No own web pages (Settings has a
# printer page), no sharing of our printers with the network, and no copy of every printed document for a day.
for setting in "IdleExitTimeout 60" "WebInterface No" "Browsing No" "PreserveJobFiles No"; do
    sed -i "/^${setting% *} /d" /etc/cups/cupsd.conf
    echo "$setting" >>/etc/cups/cupsd.conf
done
cupsd -t

# Which release of the desktop shell this is ("2.2"), so its own release advert can be skipped.
rpm -q --qf '%{VERSION}' dms | grep -oE '^[0-9]+\.[0-9]+' >/usr/share/myos/shell-version
