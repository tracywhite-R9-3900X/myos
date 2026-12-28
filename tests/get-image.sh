#!/usr/bin/env bash
# Gets a version of the OS to build on, as localhost/myos:VERSION. Prefers the published one, because
# that passed every test. If there is none yet, builds it here. Prints "tested" or "untested".
# Usage: get-image.sh latest|nvidia|nvidia-lts    Needs: GITHUB_REPOSITORY, GITHUB_ACTOR, TOKEN
set -euo pipefail
version=$1
image="ghcr.io/${GITHUB_REPOSITORY,,}:$version"
{
    sudo podman login ghcr.io -u "$GITHUB_ACTOR" --password-stdin <<<"$TOKEN"
    # Only what we signed, once there are keys. The tools here know one key at a time, so each gets its turn.
    get() {
        shopt -s nullglob; local key keys=(system_files/usr/share/myos/keys/*.pub)
        ((${#keys[@]})) || { sudo podman pull -q "$image"; return; }
        for key in "${keys[@]}"; do
            sudo signing/trust.sh system_files/usr/share/myos/keys "${key##*/}" || exit 1
            if sudo podman pull -q "$image"; then return; fi
        done
        ! sudo skopeo inspect --no-tags "docker://$image" >/dev/null 2>&1 || { echo "::error::$image is there, but not signed by us."; exit 1; }
        return 1
    }
    if get; then
        sudo podman tag "$image" "localhost/myos:$version"
        result=tested
    else
        echo "::notice::$image is not published yet. Building it here to try it."
        result=untested
        if [[ "$version" == latest ]]; then
            sudo podman build -q --pull=newer -t localhost/myos:latest .
        else
            kind=${version#nvidia}; kind=${kind#-}
            "$0" latest
            drivers=$(sudo nvidia/get-drivers.sh "${kind:-open}" localhost/myos:latest)
            sudo podman build -f Containerfile.nvidia --build-arg "DRIVERS=$drivers" -t "localhost/myos:$version" .
            sudo podman rmi -f "$drivers"
        fi
    fi
} >&2
echo "$result"
