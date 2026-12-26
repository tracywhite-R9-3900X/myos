#!/usr/bin/env bash
# Finds the ready-made NVIDIA driver for the kernel in our image, and downloads it only if Universal
# Blue really signed it. Prints the exact version to build with.
# Usage: get-drivers.sh open|lts OS_IMAGE
#   open: GTX 16 series, RTX and newer.   lts: GTX 750 up to the GTX 10 series.
set -euo pipefail

kind=$1 image=$2
here=$(dirname "$(realpath "$0")")
repo="ghcr.io/ublue-os/akmods-nvidia-$kind"

kernel=$(podman run --rm --network none "$image" ls /usr/lib/modules)
[[ "$kernel" =~ ^[0-9][^[:space:]]*\.x86_64$ ]] || { echo "Expected one kernel, found: $kernel" >&2; exit 1; }
fedora=$(podman run --rm --network none "$image" rpm -E %fedora)
tag="main-$fedora-${kernel%.x86_64}"

# Refuse anything from Universal Blue that is not signed with their key.
mkdir -p /etc/containers/registries.d
cat >/etc/containers/registries.d/ublue-os.yaml <<'YAML'
docker:
  ghcr.io/ublue-os:
    use-sigstore-attachments: true
YAML
cat >/etc/containers/policy.json <<'JSON'
{
  "default": [{"type": "insecureAcceptAnything"}],
  "transports": {"docker": {"ghcr.io/ublue-os": [{
    "type": "sigstoreSigned",
    "keyPath": "/etc/containers/ublue-os-image.pub",
    "signedIdentity": {"type": "matchRepository"}
  }]}}
}
JSON

# First prove the check works: with a wrong key, the download must be refused.
trusted=/etc/containers/ublue-os-image.pub
openssl ecparam -name prime256v1 -genkey -noout | openssl ec -pubout -out "$trusted" 2>/dev/null
if answer=$(podman pull -q "$repo:$tag" 2>&1); then
    echo "A driver with the wrong signature was accepted. Stopping." >&2; exit 1
fi
echo "With a wrong key: refused, as it should be. (${answer##*$'\n'})" >&2

cp "$here/keys/ublue-os-image.pub" "$trusted"
if ! podman pull -q "$repo:$tag" >&2; then
    echo "No signed $kind driver for kernel $kernel yet ($repo:$tag)." >&2
    echo "Universal Blue usually publishes it within a day of a new kernel. Nothing was published." >&2
    exit 1
fi
podman image inspect "$repo:$tag" --format '{{index .RepoDigests 0}}'
