#!/usr/bin/env bash
# Turn services on or off, then clean up.
set -euo pipefail

systemctl set-default graphical.target
systemctl preset greetd.service bluetooth.service NetworkManager.service \
    power-profiles-daemon.service sshd.service myos-first-boot.service
systemctl --global preset dms.service pipewire.socket pipewire-pulse.socket wireplumber.service

# The base image restarts the PC by itself to apply updates. Never do that to a desktop user.
systemctl mask bootc-fetch-apply-updates.timer

# Fail now if the kernel is ambiguous: a bootable image must have exactly one.
kernels=(/usr/lib/modules/*/vmlinuz)
((${#kernels[@]} == 1)) || { echo "Expected 1 kernel, found ${#kernels[@]}" >&2; exit 1; }

dnf5 clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /var/lib/rhsm /var/tmp/*
