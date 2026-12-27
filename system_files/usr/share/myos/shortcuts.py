#!/usr/bin/python3
"""The shortcuts with a title, for the page with all shortcuts. Also the ones from Settings and from user.kdl.

Prints JSON: [{"title": heading, "keys": [{"keys": ["Mod", "E"], "title": "Files"}]}]
"""
import json
import os
import re

OURS = "/usr/share/myos/niri/defaults.kdl"
THEIRS = [os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "niri", name) for name in ("dms/binds.kdl", "user.kdl")]
LINE = re.compile(r'^\s*("?)([A-Za-z0-9_+]+)\1(?=[\s{])([^{]*)\{')
TITLE = re.compile(r'hotkey-overlay-title=(?:"((?:[^"\\]|\\.)*)"|(null))')


def read(file):
    """[heading or None, keys, title or None] for each line with a shortcut."""
    try:
        with open(file, encoding="utf-8", errors="replace") as opened:
            lines = opened.read().split("\n")
    except OSError:
        return
    heading, inside = None, False
    for line in lines:
        if re.match(r"\s*//#", line):
            heading = line.split("#", 1)[1].strip()
        elif re.match(r"\s*binds\s*\{", line):
            inside = True
        elif line.startswith("}"):
            inside = False
        elif inside and (match := LINE.match(line.replace("//+ ", "", 1))):
            title = TITLE.search(match[3])
            yield heading, match[2], re.sub(r"\\(.)", r"\1", title[1]) if title and title[1] is not None else None


groups, place = {}, {}
for heading, keys, title in read(os.environ.get("MYOS_SHORTCUTS", OURS)):
    if title:
        groups.setdefault(heading, {})[keys] = title
        place[keys.lower()] = (heading, keys)
for file in THEIRS:
    for _, keys, title in read(file):
        # The same keys do something else now.
        if keys.lower() in place:
            heading, old = place.pop(keys.lower())
            groups[heading].pop(old, None)
        if title:
            groups.setdefault("Your own", {})[keys] = title
            place[keys.lower()] = ("Your own", keys)
print(json.dumps([{"title": heading, "keys": [{"keys": keys.split("+"), "title": title} for keys, title in found.items()]} for heading, found in groups.items() if found]))
