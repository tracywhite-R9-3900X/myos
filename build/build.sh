#!/usr/bin/env bash
# Runs inside the image while it is being built.
set -euo pipefail

for step in /ctx/build/[0-9]*.sh; do
    echo "::group::$(basename "$step")"
    "$step"
    echo "::endgroup::"
done
