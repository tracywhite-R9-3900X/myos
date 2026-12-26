#!/usr/bin/bash
# Runs after every good start. If the PC just came back from a version that did not work, remember
# which one, so it is not installed again and the owner can be told.
set -u
state=/var/lib/myos
[[ -s "$state/updating-to" ]] || exit 0
tried=$(<"$state/updating-to")

status=$(bootc status --json) || exit 0
running=$(jq -r '.status.booted.image.imageDigest // empty' <<<"$status")
other=$(jq -r '.status.rollback.image.imageDigest // empty' <<<"$status")

if [[ "$running" == "$tried" ]]; then
    echo "The update worked."
    rm -f "$state/bad-version"
elif [[ "$other" == "$tried" ]]; then
    echo "The update did not work and was undone."
    # ">|" because greenboot runs this with "bash -C", which refuses to overwrite files.
    printf '%s\n' "$tried" >|"$state/bad-version"
fi # Otherwise the update was never finished, for example after a power cut. It may be tried again.
rm -f "$state/updating-to"
