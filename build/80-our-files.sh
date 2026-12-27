#!/usr/bin/env bash
# Our settings go on last so they win over the packages' defaults.
set -euo pipefail

cp -a /ctx/system_files/. /

# Where apps come from. Checked for the signing key so a broken download cannot slip through.
install -d /etc/flatpak/remotes.d
curl -fsSL --retry 3 -o /etc/flatpak/remotes.d/flathub.flatpakrepo \
    https://dl.flathub.org/repo/flathub.flatpakrepo
grep -q '^GPGKey=' /etc/flatpak/remotes.d/flathub.flatpakrepo

# A broken desktop config must fail the build, not the user's login.
niri --version
HOME=/etc/skel niri validate -c /etc/skel/.config/niri/config.kdl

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
# Only there when the file could be opened. Otherwise the desktop does what it always did, and still starts.
echo "DMS_SHELL_DIR=/run/myos/desktop" >"$shell/myos.env"
chmod -R u=rwX,go=rX "$shell"; find "$shell" -exec touch -h {} +
dnf5 -y install --setopt=install_weak_deps=False erofs-utils
mkfs.erofs --all-root -zlz4hc /usr/share/myos/desktop.erofs "$shell"
dnf5 -y remove erofs-utils
rm -rf "$unpacked"

# The print service stops after a minute without work, but only with these settings. No own web pages (Settings has a
# printer page), no sharing of our printers with the network, and no copy of every printed document for a day.
for setting in "IdleExitTimeout 60" "WebInterface No" "Browsing No" "PreserveJobFiles No"; do
    sed -i "/^${setting% *} /d" /etc/cups/cupsd.conf
    echo "$setting" >>/etc/cups/cupsd.conf
done
cupsd -t

# Which release of the desktop shell this is ("2.2"), so its own release advert can be skipped.
rpm -q --qf '%{VERSION}' dms | grep -oE '^[0-9]+\.[0-9]+' >/usr/share/myos/shell-version
