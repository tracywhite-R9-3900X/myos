#!/usr/bin/env bash
# Turn services on or off, then clean up.
set -euo pipefail

systemctl set-default graphical.target
systemctl preset greetd.service bluetooth.service NetworkManager.service \
    power-profiles-daemon.service sshd.service sshd.socket \
    systemd-oomd.service myos-first-boot.timer myos-auto-update.timer myos-check-picture.service \
    greenboot-healthcheck.service greenboot-set-rollback-trigger.service
systemctl preset cups.socket cups.path
# "Enable" would start it with the PC. This is only the name under which apps ask for it.
ln -s avahi-daemon.service /usr/lib/systemd/system/dbus-org.freedesktop.Avahi.service
for unit in avahi-daemon.service avahi-daemon.socket; do
    if systemctl cat "$unit" >/dev/null 2>&1; then systemctl preset "$unit"; fi
done
systemctl --global preset dms.service pipewire.socket pipewire-pulse.socket wireplumber.service myos-update-notice.service myos-drive-notice.timer myos-welcome.service

# "preset" says nothing about a name that is missing from our list in system-preset or user-preset: it stays off.
for unit in /usr/lib/systemd/{system,user}/myos-*.{service,timer}; do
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
