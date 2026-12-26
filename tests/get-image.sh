#!/usr/bin/env bash
# Gets a version of the OS to build on, as localhost/myos:VERSION. Prefers the published one, because
# that passed every test. If there is none yet, builds it here. Prints "tested" or "untested".
# Usage: get-image.sh latest|nvidia|nvidia-lts    Needs: GITHUB_REPOSITORY, GITHUB_ACTOR, TOKEN
set -euo pipefail
version=$1
image="ghcr.io/${GITHUB_REPOSITORY,,}:$version"
{
    sudo podman login ghcr.io -u "$GITHUB_ACTOR" --password-stdin <<<"$TOKEN"
    if sudo podman pull -q "$image"; then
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
