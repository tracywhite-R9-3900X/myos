#!/usr/bin/env bash
# Packs our part of an image into many small layers, so an update downloads only what changed. See split-layers.py.
# Usage: split.sh IMAGE [IMAGE BELOW IT]     Runs outside the image, as root, on images in the container storage.
set -euo pipefail
image=$1 below=${2:-}
here=$(dirname "$(readlink -f "$0")")
work=$(mktemp -d /var/tmp/split.XXXXXX)
trap 'rm -rf "${work:?}"' EXIT

layers() { podman image inspect "$1" --format '{{json .RootFS.Layers}}'; }
if [[ -n "$below" ]]; then
    keep=$(jq -en --argjson all "$(layers "$image")" --argjson base "$(layers "$below")" 'if $all[:($base | length)] == $base then $base | length else empty end') ||
        { echo "$image was not made from $below." >&2; exit 1; }
else
    # Fedora writes down which layer is the last one of its own.
    last=$(podman image inspect "$image" --format '{{index .Labels "ostree.final-diffid"}}')
    keep=$(layers "$image" | jq -e --arg last "$last" 'index($last) + 1')
fi

# Everything about every file but its content, to compare before and after.
list() {
    local folder; folder=$(podman image mount "$image")
    (cd "$folder" && find . -type d -printf '%P %y %m %U:%G\n' -o -printf '%P %y %m %U:%G %s %n %l\n' | LC_ALL=C sort; getcap -r . 2>/dev/null | LC_ALL=C sort) >"$1"
    podman image unmount "$image" >/dev/null
}
list "$work/before"
podman run --rm --network none "$image" rpm -qa --qf '[%{=SOURCERPM}\t%{FILENAMES}\n]' | sed -E 's/-[^-\t]+-[^-\t]+\.src\.rpm\t/\t/' >"$work/owners"
skopeo copy -q "containers-storage:$image" "dir:$work/image"
python3 -I "$here/split-layers.py" "$work/image" "$work/owners" "$keep"
skopeo copy -q "dir:$work/image" "containers-storage:$image"
list "$work/after"
diff "$work/before" "$work/after" >&2 || { echo "Splitting changed something." >&2; exit 1; }
