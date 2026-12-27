#!/usr/bin/python3
"""The work behind "Password, time zone and keyboard" (welcome/Account.qml).

zones          all places to choose from, and the one in use, as JSON
zone ID        use another one, such as Europe/Lisbon
keyboards      all keyboards to choose from, and the one in use, as JSON
keyboard ID    use another one, such as pt: or us:intl
installed      the installer calls this at its end, see installed() below
password       reads ["old", "new"] from the standard input and says how it went: done, wrong, weak, same or failed
"""
import ctypes
import datetime
import gettext
import json
import os
import pty
import re
import select
import subprocess
import sys
import time
import xml.etree.ElementTree
import zoneinfo

PLACES = os.environ.get("MYOS_PLACES", "/usr/share/myos/places.json")  # made by build/places.py
KEYBOARDS = os.environ.get("MYOS_KEYBOARDS", "/usr/share/X11/xkb/rules/evdev.xml")
LANGUAGE = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "en")[:2]


def zones():
    link = os.path.realpath("/etc/localtime").replace("/Etc/", "/")
    now = datetime.datetime.now(datetime.timezone.utc)
    with open(PLACES, encoding="utf-8") as file:
        places = json.load(file)
    found = []
    for name, names in places.items():
        try:
            there = now.astimezone(zoneinfo.ZoneInfo(name)).strftime("%H:%M")
        except (OSError, ValueError, zoneinfo.ZoneInfoNotFoundError):
            continue
        city, country = names.get(LANGUAGE) or names["en"]
        # Also found by its names in the other languages: people type what they know.
        others = " ".join(sorted({word for pair in names.values() for word in pair}))
        found.append([name, city, country, there, others + " " + name.replace("/", " ").replace("_", " ")])
    found.sort(key=lambda one: one[1])
    return {"zone": link.split("/zoneinfo/")[-1] if "/zoneinfo/" in link else "UTC", "zones": found}


def latin(code, kind):
    """Can the letters from a to z be typed on it? Not on a Greek or Russian one, and then no password, address or command."""
    lib = ctypes.CDLL("libxkbcommon.so.0")
    for name in ("xkb_context_new", "xkb_keymap_new_from_names"):
        getattr(lib, name).restype = ctypes.c_void_p
    names = (ctypes.c_char_p * 5)(None, None, code.encode(), kind.encode(), None)
    keymap = ctypes.c_void_p(lib.xkb_keymap_new_from_names(ctypes.c_void_p(lib.xkb_context_new(0)), names, 0))
    if not keymap:
        return True
    letters, signs = set(), ctypes.POINTER(ctypes.c_uint32)()
    for key in range(lib.xkb_keymap_min_keycode(keymap), lib.xkb_keymap_max_keycode(keymap) + 1):
        for one in range(lib.xkb_keymap_key_get_syms_by_level(keymap, key, 0, 0, ctypes.byref(signs))):
            if ord("a") <= signs[one] <= ord("z"):
                letters.add(signs[one])
    return len(letters) > 13


def installed(root="/"):
    """A keyboard without Latin letters was picked while installing. The American one stays too, as the second one here:
    the password was typed on the first. Nothing is changed when there are two already."""
    for file, layout, variant in (("etc/X11/xorg.conf.d/00-keyboard.conf", r'(Option\s+"XkbLayout"\s+")([^"]*)()', r'(Option\s+"XkbVariant"\s+")([^"]*)()'),
                                  ("etc/vconsole.conf", r'(?m)(^XKBLAYOUT="?)([^"\n]*)()', r'(?m)(^XKBVARIANT="?)([^"\n]*)()')):
        path = os.path.join(root, file)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as old:
            text = old.read()
        code, kind = re.search(layout, text), re.search(variant, text)
        if not code or not code[2] or "," in code[2] or latin(code[2], kind[2] if kind else ""):
            continue
        for part, more in ((layout, ",us"), (variant, ",")):
            text = re.sub(part, lambda found, more=more: found[1] + found[2] + more, text, count=1)
        with open(path, "w", encoding="utf-8") as new:
            new.write(text)


def countries():
    """"PT" is Portugal, in all our languages. Through the time zones, because their list already knows the names."""
    found = {}
    try:
        with open(PLACES, encoding="utf-8") as file:
            places = json.load(file)
        with open("/usr/share/zoneinfo/zone.tab", encoding="utf-8") as file:
            for code, _, name, *_ in (line.rstrip("\n").split("\t") for line in file if not line.startswith("#")):
                found.setdefault(code, set()).update(pair[1] for pair in places.get(name, {}).values())
    except (OSError, ValueError):
        pass  # then a keyboard is only found by its own name
    return {code: " ".join(sorted(names)) for code, names in found.items()}


def keyboards():
    """The list of the system, with its names in the language of the desktop. "us:intl" is the layout "us", the kind "intl"."""
    ours = {one: gettext.translation("xkeyboard-config", languages=[one], fallback=True).gettext for one in ("en", "pt", "es", "fr", "de")}
    translate = ours.get(LANGUAGE, ours["en"])
    found, country = [], countries()
    for layout in xml.etree.ElementTree.parse(KEYBOARDS).getroot().iter("layout"):
        code = layout.findtext("configItem/name", "")
        if code == "custom":
            continue
        codes = [one.text or "" for one in layout.iter("iso3166Id")]
        where = " ".join(codes + [country.get(one, "") for one in codes])
        for item in [layout.find("configItem"), *layout.findall("variantList/variant/configItem")]:
            kind = "" if item is layout.find("configItem") else item.findtext("name", "")
            english = item.findtext("description", code)
            # Also found by its names in the other languages, as the cities are.
            others = " ".join(sorted({english, *(one(english) for one in ours.values())}))
            found.append([f"{code}:{kind}", translate(english), "", "", f"{others} {code} {where}"])
    found.sort(key=lambda one: (one[1].casefold(), one[0]))
    now = {}
    for name in ("X11Layout", "X11Variant"):
        said = subprocess.run(["busctl", "--json=short", "get-property", "org.freedesktop.locale1", "/org/freedesktop/locale1", "org.freedesktop.locale1", name],
                              capture_output=True, text=True, timeout=20, check=False).stdout
        now[name] = (json.loads(said)["data"] if said else "").split(",")
    # Nothing written down means the American one. Of two, that one is only there to help, see "keyboard" below.
    place = next((place for place, code in enumerate(now["X11Layout"]) if code not in ("", "us")), 0)
    kind = now["X11Variant"][place] if place < len(now["X11Variant"]) else ""
    return {"keyboard": f'{now["X11Layout"][place] or "us"}:{kind}', "keyboards": found}


def password(old, new):
    """Uses "passwd", the way a person would. It also gives the saved passwords of apps the new one, so they stay open."""
    if "\n" in old + new or "\0" in old + new or not old or not new:
        return "failed"
    child, terminal = pty.fork()
    if child == 0:
        os.environ["LC_ALL"] = "C"
        os.execv("/usr/bin/passwd", ["passwd"])
    answers, said, last, end = [old, new, new], "", "", time.monotonic() + 40
    while time.monotonic() < end:
        if not select.select([terminal], [], [], 1)[0]:
            continue
        try:
            part = os.read(terminal, 4096).decode(errors="replace")
        except OSError:  # it has ended
            break
        if not part:
            break
        said += part
        last += part
        if re.search(r"password: ?$", last, re.I):
            # It asks for the new one again from the start when it does not like it. Then the reason is what counts.
            if not answers or (len(answers) == 1 and "BAD PASSWORD" in said):
                break
            time.sleep(0.1)  # it throws away what was typed before it asked
            os.write(terminal, (answers.pop(0) + "\n").encode())
            last = ""
    os.close(terminal)
    if os.waitstatus_to_exitcode(os.waitpid(child, 0)[1]) == 0:
        return "done"
    if len(answers) == 2:
        return "wrong"
    if re.search(r"BAD PASSWORD: .*(same as|too similar|case changes)", said):
        return "same"
    return "weak" if "BAD PASSWORD" in said else "failed"


if __name__ == "__main__":
    if sys.argv[1:] == ["zones"]:
        print(json.dumps(zones(), ensure_ascii=False))
    elif sys.argv[1:2] == ["zone"] and len(sys.argv) == 3 and sys.argv[2] in zoneinfo.available_timezones():
        if subprocess.run(["timedatectl", "set-timezone", sys.argv[2]], timeout=120, check=False).returncode:
            sys.exit(1)
        # The desktop asks for the time zone only once, when it starts. Programs that are open stay open.
        subprocess.run(["systemctl", "--user", "try-restart", "dms.service"], timeout=60, check=False)
    elif sys.argv[1:2] == ["installed"]:
        installed(*sys.argv[2:3])
    elif sys.argv[1:] == ["keyboards"]:
        print(json.dumps(keyboards(), ensure_ascii=False))
    elif sys.argv[1:2] == ["keyboard"] and len(sys.argv) == 3 and sys.argv[2] in [one[0] for one in keyboards()["keyboards"]]:
        layout, kind = sys.argv[2].split(":")
        # Without Latin letters, the American one stays as well, and first: the password was typed on one that has them.
        two = not latin(layout, kind)
        # For the login screen too. The desktop notices it by itself, unless one was typed into its own Settings.
        if subprocess.run(["localectl", "set-x11-keymap", "us," + layout if two else layout, "", "," + kind if two else kind, ""], timeout=120, check=False).returncode:
            sys.exit(1)
        for setting in ("keyboardLayouts", "keyboardVariants", "keyboardOptions", "keyboardModel", "keyboardKeymapFile"):
            typed = subprocess.run(["dms", "ipc", "call", "settings", "get", setting], capture_output=True, text=True, timeout=20, check=False)
            if typed.returncode == 0 and typed.stdout.strip() not in ("", '""'):
                subprocess.run(["dms", "ipc", "call", "settings", "set", setting, ""], timeout=20, check=False, stdout=subprocess.DEVNULL)
        # The new one is the one to try now. The desktop needs a moment to notice it.
        for _ in range(20 if two else 0):
            said = subprocess.run(["niri", "msg", "--json", "keyboard-layouts"], capture_output=True, text=True, timeout=20, check=False).stdout
            if len(json.loads(said or "{}").get("names", [])) == 2:
                subprocess.run(["niri", "msg", "action", "switch-layout", "1"], timeout=20, check=False)
                break
            time.sleep(0.2)
        print("two" if two else "one")
    elif sys.argv[1:] == ["password"]:
        print(password(*json.loads(sys.stdin.readline())))
    else:
        sys.exit(2)
