#!/usr/bin/env bash
# Makes the lists for the emoji window, in a separate step that is thrown away afterwards: its sources are 130 MB.
set -euo pipefail
dnf5 -y install --setopt=install_weak_deps=False cldr-emoji-annotation unicode-emoji google-noto-color-emoji-fonts fontconfig
font=$(fc-list ':family=Noto Color Emoji' file | head -n 1 | tr -d ': ')
python3 -I /emoji.py /usr/share/unicode/emoji/emoji-test.txt /usr/share/unicode/cldr/common "$(fc-query --format '%{charset}' "$font")" /out/usr/share/myos/emoji
