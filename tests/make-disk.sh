#!/usr/bin/env bash
# Turns an OS image into a test disk with a test user in it: out/qcow2/disk.qcow2 and an SSH key.
# Usage: make-disk.sh IMAGE BUILDER_IMAGE
set -euo pipefail
image=$1 builder=$2

mkdir -p out
[[ -f key ]] || ssh-keygen -q -t ed25519 -N '' -f key
cat >test-disk.toml <<TOML
[[customizations.user]]
name = "tester"
password = "tester"
key = "$(cat key.pub)"
groups = ["wheel"]
[customizations.kernel]
append = "systemd.wants=sshd.service console=tty0 console=ttyS0"
[[customizations.filesystem]]
mountpoint = "/"
minsize = "25 GiB"
TOML
sudo podman run --rm --privileged --security-opt label=type:unconfined_t \
    -v ./test-disk.toml:/config.toml:ro -v ./out:/output \
    -v /var/lib/containers/storage:/var/lib/containers/storage \
    "$builder" --type qcow2 --rootfs btrfs "$image"
sudo chown -R "$USER" out
