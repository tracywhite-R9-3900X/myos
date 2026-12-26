#!/usr/bin/env bash
# umu-launcher runs Windows programs with Valve's Proton. Pinned to an exact file by checksum.
set -euo pipefail

version=1.4.4
sha256=eb590691841f7fad3fc3ad8fd5db4ccb87849fe7948e62b28ece7a4ee48cc851
url="https://github.com/Open-Wine-Components/umu-launcher/releases/download/$version/umu-launcher-$version-zipapp.tar"

curl -fsSL --retry 3 -o /tmp/umu.tar "$url"
echo "$sha256  /tmp/umu.tar" | sha256sum --check --strict
tar -xf /tmp/umu.tar -C /tmp
install -Dm0755 /tmp/umu/umu-run /usr/bin/umu-run
