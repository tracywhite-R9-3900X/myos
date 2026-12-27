#!/usr/bin/env bash
# Makes the four programs that we compile ourselves, in a separate step that is thrown away afterwards.
#
# 1. The keyboard on the screen, from its source.
# Why not from Fedora: it has none that works with niri (tried: stevia needs Phosh, cosmic-osk needs COSMIC).
# To update: put the commit of a newer release here. https://github.com/jjsullivan5196/wvkbd/releases
set -euo pipefail
source=https://github.com/jjsullivan5196/wvkbd
version=0.21.1 commit=4ae78249f39e1c9ce67a939d338aab2ad1e3d919

dnf5 -y install --setopt=install_weak_deps=False git-core gcc make pkgconf-pkg-config kernel-headers \
    wayland-devel libxkbcommon-devel pango-devel cairo-devel
# Git checks that what arrives is exactly this commit.
git init -q /tmp/wvkbd && cd /tmp/wvkbd
git fetch -q --depth 1 "$source" "$commit" && git checkout -q FETCH_HEAD
[[ "$(git rev-parse HEAD)" == "$commit" ]]
# One change: it only learns where the mouse is when the mouse moves. When the keyboard opens under a mouse that
# lies still, the first click got lost. Now it also looks when the mouse gets onto the keyboard.
python3 - main.c <<'PY'
import re, sys
text = open(sys.argv[1]).read()
new, count = re.subn(r"(\nwl_pointer_enter\([^)]*\)\n\{\n)(\}\n)",
                     r"\1    cur_x = wl_fixed_to_int(surface_x);\n    cur_y = wl_fixed_to_int(surface_y);\n\2", text)
if count != 1:
    sys.exit("The change to the keyboard no longer fits. Look at wl_pointer_enter in main.c.")
open(sys.argv[1], "w").write(new)
PY
CC="gcc -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=3 -fPIE" LDFLAGS="-pie -Wl,-z,relro,-z,now" \
    make LAYOUT=deskintl wvkbd-deskintl
install -Ds -m 755 wvkbd-deskintl /out/usr/bin/wvkbd-deskintl
install -Dm 644 -t /out/usr/share/licenses/wvkbd COPYING COPYING_WESTON LICENSE
printf 'wvkbd %s, from %s commit %s. One change: see build/screen-keyboard.sh in our source.\n' "$version" "$source" "$commit" >/out/usr/share/licenses/wvkbd/SOURCE

# 2. The Windows key alone opens the app menu. Our own, see the top of windows-key.c.
gcc -O2 -Wall -Wextra -Werror -fstack-protector-strong -D_FORTIFY_SOURCE=3 -fPIE -pie -Wl,-z,relro,-z,now /windows-key.c -o /tmp/windows-key
install -Ds -m 755 /tmp/windows-key /out/usr/libexec/myos/windows-key

# 3. Files dragged from the file manager into other apps. Our own, see the top of share-dragged-files.c.
dnf5 -y install --setopt=install_weak_deps=False gtk3-devel Thunar-devel
# shellcheck disable=SC2046 # these are lists of words
gcc -O2 -Wall -Wextra -Werror -fstack-protector-strong -D_FORTIFY_SOURCE=3 -shared -fPIC -Wl,-z,relro,-z,now $(pkg-config --cflags thunarx-3 gtk+-3.0 gtk+-wayland-3.0 wayland-client) \
    /share-dragged-files.c -o /tmp/share-dragged-files.so $(pkg-config --libs thunarx-3 gtk+-3.0 wayland-client)
install -Ds -m 755 /tmp/share-dragged-files.so /out/usr/lib64/thunarx-3/share-dragged-files.so

# 4. Keeps the app store from freezing. Our own, see the top of app-store-lock.c.
gcc -O2 -Wall -Wextra -Werror -fstack-protector-strong -D_FORTIFY_SOURCE=3 -shared -fPIC -Wl,-z,relro,-z,now /app-store-lock.c -o /tmp/app-store-lock.so
install -Ds -m 755 /tmp/app-store-lock.so /out/usr/lib64/myos/app-store-lock.so
