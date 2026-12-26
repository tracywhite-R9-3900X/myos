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

# Name shown at boot. ID stays "fedora" for now: the installer builder looks it up.
sed -i -e 's/^NAME=.*/NAME="myos"/' -e 's/^PRETTY_NAME=.*/PRETTY_NAME="myos (alpha)"/' /usr/lib/os-release

# Which release of the desktop shell this is ("2.2"), so its own release advert can be skipped.
rpm -q --qf '%{VERSION}' dms | grep -oE '^[0-9]+\.[0-9]+' >/usr/share/myos/shell-version
