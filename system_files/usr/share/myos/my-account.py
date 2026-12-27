#!/usr/bin/python3
"""The work behind "Password, time zone and keyboard" (welcome/Account.qml).

zones          all places to choose from, and the one in use, as JSON
zone ID        use another one, such as Europe/Lisbon
keyboards      all keyboards to choose from, and the one in use, as JSON
keyboard ID    use another one, such as pt: or us:intl
password       reads ["old", "new"] from the standard input and says how it went: done, wrong, weak, same or failed
"""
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


def keyboards():
    """The list of the system, with its names in the language of the desktop. "us:intl" is the layout "us", the kind "intl"."""
    wanted = {"pt": ["pt"], "en": ["en"]}.get(LANGUAGE, [LANGUAGE])
    translate = gettext.translation("xkeyboard-config", languages=wanted, fallback=True).gettext
    found = []
    for layout in xml.etree.ElementTree.parse(KEYBOARDS).getroot().iter("layout"):
        code = layout.findtext("configItem/name", "")
        if code == "custom":
            continue
        countries = " ".join(one.text or "" for one in layout.iter("iso3166Id"))
        for item in [layout.find("configItem"), *layout.findall("variantList/variant/configItem")]:
            kind = "" if item is layout.find("configItem") else item.findtext("name", "")
            english = item.findtext("description", code)
            found.append([f"{code}:{kind}", translate(english), "", "", f"{english} {code} {countries}"])
    found.sort(key=lambda one: (one[1].casefold(), one[0]))
    now = {}
    for name in ("X11Layout", "X11Variant"):
        said = subprocess.run(["busctl", "--json=short", "get-property", "org.freedesktop.locale1", "/org/freedesktop/locale1", "org.freedesktop.locale1", name],
                              capture_output=True, text=True, timeout=20, check=False).stdout
        now[name] = (json.loads(said)["data"] if said else "").split(",")[0]
    # Nothing written down means the American one.
    return {"keyboard": f'{now["X11Layout"] or "us"}:{now["X11Variant"]}', "keyboards": found}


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
    elif sys.argv[1:] == ["keyboards"]:
        print(json.dumps(keyboards(), ensure_ascii=False))
    elif sys.argv[1:2] == ["keyboard"] and len(sys.argv) == 3 and sys.argv[2] in [one[0] for one in keyboards()["keyboards"]]:
        layout, kind = sys.argv[2].split(":")
        # For the login screen too. The desktop notices it by itself, unless one was typed into its own Settings.
        if subprocess.run(["localectl", "set-x11-keymap", layout, "", kind, ""], timeout=120, check=False).returncode:
            sys.exit(1)
        for setting in ("keyboardLayouts", "keyboardVariants"):
            typed = subprocess.run(["dms", "ipc", "call", "settings", "get", setting], capture_output=True, text=True, timeout=20, check=False)
            if typed.returncode == 0 and typed.stdout.strip() not in ("", '""'):
                subprocess.run(["dms", "ipc", "call", "settings", "set", setting, ""], timeout=20, check=False, stdout=subprocess.DEVNULL)
    elif sys.argv[1:] == ["password"]:
        print(password(*json.loads(sys.stdin.readline())))
    else:
        sys.exit(2)
