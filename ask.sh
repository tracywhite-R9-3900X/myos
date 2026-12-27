flatpak remotes; flatpak update --appstream flathub 2>&1 | tail -3; ls -la /var/lib/flatpak/appstream/flathub/x86_64/active/ 2>&1
cat >/tmp/sc.py <<'PY'
# What people should know about an app before it is installed: did its maker confirm it, and what can it reach?
# store-check.py APP    prints JSON. Reads only the list that the app store already has, and what Flathub says about the app.
#   confirmed  true: the maker confirmed it. false: not. null: the app is in none of the lists
#   can        "everything", "files", "read", "folders", "drives", "devices", "microphone", "internet". null: not known
import configparser
import glob
import gzip
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

LISTS = os.environ.get("MYOS_APP_LISTS", "/var/lib/flatpak/appstream")
LANGUAGE = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "").split(".")[0]


def in_lists(app):
    """The entry of the app and the name of the list, for example "flathub"."""
    own = os.path.expanduser("~/.local/share/flatpak/appstream")
    # Flathub first: an app with the same name in another list is not the one that Flathub knows.
    for path in sorted(glob.glob(LISTS + "/*/x86_64/active/appstream.xml.gz"), key=lambda p: "/flathub/" not in p) \
            + glob.glob(own + "/*/x86_64/active/appstream.xml.gz"):
        with gzip.open(path) as file:
            text = file.read()  # about 60 MB, for less than a second
        at = text.find(b">app/" + app.encode() + b"/")
        if at < 0:
            continue
        start = max(text.rfind(b"<component ", 0, at), text.rfind(b"<component>", 0, at))
        end = text.find(b"</component>", at)
        if start >= 0 and end >= 0:
            return ET.fromstring(text[start:end + len(b"</component>")]), path.split("/")[-4]
    return None, ""


def text_of(entry, tag):
    """The text in the language of the desktop, or else the one without a language."""
    found = {node.get("{http://www.w3.org/XML/1998/namespace}lang", ""): (node.text or "").strip() for node in entry.findall(tag)}
    return found.get(LANGUAGE) or found.get(LANGUAGE.split("_")[0]) or found.get("") or ""


def folder(name):
    """A folder as people see it: "xdg-download/x" is "Downloads/x" or "Transferências/x". Nothing for hidden ones."""
    first, _, rest = name.partition("/")
    if first.startswith("xdg-"):
        if first in ("xdg-config", "xdg-cache", "xdg-data", "xdg-run"):
            return ""
        kind = first[4:].upper().replace("-", "")
        first = own_names().get(kind) or {"DOWNLOAD": "Downloads"}.get(kind, first[4:].capitalize())
        name = first + ("/" + rest if rest else "")
    return "" if "/." in name or name.startswith("/") and not name.startswith("/home/") else name


def own_names():
    """The names of the folders for pictures, music and so on, as they are on this PC."""
    try:
        with open(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")) + "/user-dirs.dirs") as file:
            return dict(re.findall(r'^XDG_(\w+)_DIR="\$HOME/(.+)"$', file.read(), re.M))
    except OSError:
        return {}


def reach(app, remote):
    try:
        got = subprocess.run(["flatpak", "remote-info", "--show-metadata", remote or "flathub", app], capture_output=True, text=True, timeout=12)
    except (OSError, subprocess.TimeoutExpired):
        return None, []
    rules = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
    rules.optionxform = str
    try:
        rules.read_string(got.stdout)
    except configparser.Error:
        return None, []
    if got.returncode != 0 or not rules.has_section("Application"):
        return None, []

    def values(key):
        return [v for v in rules.get("Context", key, fallback="").split(";") if v and not v.startswith("!")]

    can, folders, read, write, drives = [], [], False, False, False
    for place in values("filesystems"):
        name, _, how = place.partition(":")
        if name in ("host", "home", "~", "/", "/home", "/var/home"):
            read, write = True, write or how != "ro"
        elif name.startswith(("/media", "/run/media", "/mnt")):
            drives = True
        elif folder(name):
            folders.append(folder(name))
    bus = rules["Session Bus Policy"] if rules.has_section("Session Bus Policy") else {}
    # With this it can start programs outside its box, so the box holds nothing back.
    if any(bus.get(name) in ("talk", "own") for name in ("org.freedesktop.Flatpak", "org.freedesktop.Flatpak.*", "org.freedesktop.*", "org.freedesktop.systemd1")) \
            or "session-bus" in values("sockets"):
        return ["everything"], []
    if read:
        can.append("files" if write else "read")
    if folders and not write:
        can.append("folders")
    if drives and not write:
        can.append("drives")
    if "all" in values("devices"):
        can.append("devices")
    if "pulseaudio" in values("sockets"):
        can.append("microphone")
    if "network" in values("shared"):
        can.append("internet")
    return can, sorted(set(folders))


def main():
    app = sys.argv[1]
    entry, remote = in_lists(app)
    confirmed, name = None, app.split(".")[-1]
    if entry is not None:
        said = [v.text for v in entry.findall("custom/value") if v.get("key") == "flathub::verification::verified"]
        confirmed = remote == "flathub" and said == ["true"]
        name = text_of(entry, "name") or name
    can, folders = (None, []) if confirmed else reach(app, remote)
    print(json.dumps({"app": app, "name": name, "from": remote, "confirmed": confirmed, "can": can, "folders": folders}))


main()
PY
for a in org.mozilla.firefox com.valvesoftware.Steam com.discordapp.Discord com.spotify.Client com.google.Chrome org.videolan.VLC com.visualstudio.code org.libreoffice.LibreOffice com.obsproject.Studio org.gimp.GIMP com.heroicgameslauncher.hgl net.lutris.Lutris com.usebottles.bottles org.kde.krita io.mpv.Mpv org.telegram.desktop com.github.tchx84.Flatseal org.none.App; do /usr/bin/time -f "%es %MkB" python3 -I /tmp/sc.py $a 2>&1 || python3 -I /tmp/sc.py $a; done
zcat /var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz | wc -c
zcat /var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz | grep -c 'verification::verified">true'; zcat /var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz | grep -c '<component '
which xdg-user-dir flatpak-spawn; ls /etc/xdg/user-dirs.defaults
