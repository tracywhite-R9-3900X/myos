#!/usr/bin/env bash
# Turn services on or off, then clean up.
set -euo pipefail

systemctl set-default graphical.target
systemctl preset greetd.service bluetooth.service NetworkManager.service \
    power-profiles-daemon.service sshd.service sshd.socket \
    systemd-oomd.service myos-first-boot.timer myos-auto-update.timer myos-update-apps.timer myos-malware-list.timer myos-check-picture.service myos-windows-start.service myos-fresh-start.service myos-windows-key.service \
    myos-spare-room-start.service myos-spare-room.timer \
    greenboot-healthcheck.service greenboot-set-rollback-trigger.service
systemctl preset cups.socket cups.path run-myos-desktop.mount
systemctl is-enabled run-myos-desktop.mount
# Something looks for this folder at every start, and reported an error because it cannot make it.
[[ -e /usr/local/sbin ]] || mkdir /usr/local/sbin

# Which app opens which kind of file. The packages made this list before our own apps came in, so ours were not on it, and
# a Word file opened as the zip file that it is inside.
update-desktop-database /usr/share/applications
grep -q '^application/vnd.openxmlformats-officedocument.wordprocessingml.document=myos-no-app.desktop' /usr/share/applications/mimeinfo.cache

# The installer offers these languages. One that does not exist here falls back to a way of writing without accents.
locales=$(locale -a)
for language in ar_EG bn_BD de_DE el_GR en_GB en_US es_ES fa_IR fr_FR he_IL hi_IN it_IT ja_JP ko_KR nl_NL pl_PL pt_BR pt_PT ru_RU \
    sv_SE th_TH tr_TR uk_UA vi_VN zh_CN zh_TW; do
    grep -qx "$language.utf8" <<<"$locales" || { echo "The language $language is missing." >&2; exit 1; }
done
# Text in any of these languages must not show as empty boxes.
for language in am ar bn de el es fa fr he hi hy ja ka km ko my pt ru ta te th tr uk ur vi zh-cn zh-tw; do
    [[ -n "$(fc-list ":lang=$language" family)" ]] || { echo "No letters for the language $language." >&2; exit 1; }
done

# Real printers on the network have names like "printer.local".
grep -q '^hosts:.*mdns4_minimal' /etc/nsswitch.conf || { echo "Printers could not be found by their name." >&2; exit 1; }
# "Enable" would start it with the PC. This is only the name under which apps ask for it.
ln -s avahi-daemon.service /usr/lib/systemd/system/dbus-org.freedesktop.Avahi.service
for unit in avahi-daemon.service avahi-daemon.socket; do
    if systemctl cat "$unit" >/dev/null 2>&1; then systemctl preset "$unit"; fi
done
systemctl --global preset dms.service pipewire.socket pipewire-pulse.socket wireplumber.service myos-update-notice.service myos-driver-notice.service myos-drive-notice.timer myos-welcome.service myos-keep-copied.service myos-game-mode.path myos-game-drives.service myos-game-drives.path myos-new-apps.path myos-screenshot.path myos-wallpaper.path myos-waiting-apps.service

# "preset" says nothing about a name that is missing from our list in system-preset or user-preset: it stays off.
for unit in /usr/lib/systemd/{system,user}/myos-*.{service,timer,path}; do
    grep -qs '^\[Install\]' "$unit" || continue
    ! grep -qx "disable ${unit##*/}" /usr/lib/systemd/{system,user}-preset/10-myos.preset || continue
    scope=--system; [[ "$unit" != */user/* ]] || scope=--global
    systemctl "$scope" is-enabled "${unit##*/}" >/dev/null || { echo "${unit##*/} would never start" >&2; exit 1; }
done

# The base image restarts the PC by itself to apply updates. Never do that to a desktop user.
systemctl mask bootc-fetch-apply-updates.timer

# Fedora adds its own app source at the first start. It also has a Firefox, so ours was fetched from
# there, which needs a logged-in user and failed. Apps come from Flathub only.
systemctl mask flatpak-add-fedora-repos.service

# The desktop asked where this PC is at every login, although nothing of ours needs to know. The answer comes
# from sending the Wi-Fi names nearby to a server. Off until the owner switches on something that needs it.
systemctl mask geoclue.service
agent=/etc/xdg/autostart/geoclue-demo-agent.desktop
if [[ -f "$agent" ]]; then sed -i '/^Hidden=/d; /^\[Desktop Entry\]/a Hidden=true' "$agent"; grep -qx Hidden=true "$agent"; fi

# Fedora counts its PCs: every few days, each one tells a server how old its installation is. The owner has not
# decided yet whether we ever send anything, so until then we do not.
systemctl mask rpm-ostree-countme.timer rpm-ostree-countme.service

# Homes that move between PCs, and logins for company networks. Both ran on every PC and nobody here can use them.
systemctl mask systemd-homed.service systemd-homed-activate.service gssproxy.service

# Nobody should be able to log in over the network unless the owner turns it on.
for unit in sshd.service sshd.socket; do
    state=$(systemctl is-enabled "$unit" 2>/dev/null || true)
    if [[ "$state" == enabled* ]]; then echo "$unit is $state, but must be off" >&2; exit 1; fi
done

# The keyboard we make ourselves must find every library it needs in this image.
if ldd /usr/bin/wvkbd-deskintl | grep "not found"; then exit 1; fi

# Fail now if the kernel is ambiguous: a bootable image must have exactly one.
kernels=(/usr/lib/modules/*/vmlinuz)
((${#kernels[@]} == 1)) || { echo "Expected 1 kernel, found ${#kernels[@]}" >&2; exit 1; }

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/lib/rhsm /var/tmp/*
