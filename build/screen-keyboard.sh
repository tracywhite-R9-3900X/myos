#!/usr/bin/env bash
# Makes the keyboard on the screen from its source, in a separate step that is thrown away afterwards.
# Why not from Fedora: it has none that works with niri (tried: stevia needs Phosh, cosmic-osk needs COSMIC).
# To update: put the commit of a newer release here. https://github.com/jjsullivan5196/wvkbd/releases
set -euo pipefail
source=https://github.com/jjsullivan5196/wvkbd
version=0.21.1 commit=4ae78249f39e1c9ce67a939d338aab2ad1e3d919

dnf5 -y install --setopt=install_weak_deps=False git-core gcc make pkgconf-pkg-config \
    wayland-devel libxkbcommon-devel pango-devel cairo-devel
# Git checks that what arrives is exactly this commit.
git init -q /tmp/wvkbd && cd /tmp/wvkbd
git fetch -q --depth 1 "$source" "$commit" && git checkout -q FETCH_HEAD
[[ "$(git rev-parse HEAD)" == "$commit" ]]
CC="gcc -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=3 -fPIE" LDFLAGS="-pie -Wl,-z,relro,-z,now" \
    make LAYOUT=deskintl wvkbd-deskintl
install -Ds -m 755 wvkbd-deskintl /out/usr/bin/wvkbd-deskintl
install -Dm 644 -t /out/usr/share/licenses/wvkbd COPYING COPYING_WESTON LICENSE
printf 'wvkbd %s, unchanged, from %s commit %s\n' "$version" "$source" "$commit" >/out/usr/share/licenses/wvkbd/SOURCE
