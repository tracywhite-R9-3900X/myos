#!/usr/bin/python3
"""Copies someone's files from the drive of another system (Windows or Linux) into their new home.

Nothing is ever written to that drive: it is opened read-only. Nothing in the new home is replaced: a file with the
same name gets "(from Windows)" behind it, and one that is already here is skipped, so a second try only does the rest.

  bring-files.py drives                 which drives could have files on them
  bring-files.py open DEVICE            open one, and say whose files are on it
  bring-files.py count HOME             what is there, one line of JSON for each folder
  bring-files.py start HOME WHAT...     copy, also when the window is closed
  bring-files.py state                  how far that is
  bring-files.py stop
  bring-files.py copy HOME WHAT...      (what "start" runs)
"""
import errno
import glob
import hashlib
import html
import json
import locale
import os
import re
import shutil
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time

FOLDERS = ["Documents", "Pictures", "Music", "Videos", "Desktop", "Downloads", "OneDrive"]
# The names in the settings file of a Linux home. There the folders have a name in the person's language.
LINUX_KEYS = {"Documents": "DOCUMENTS", "Pictures": "PICTURES", "Music": "MUSIC", "Videos": "VIDEOS",
              "Desktop": "DESKTOP", "Downloads": "DOWNLOAD"}
NOT_PEOPLE = {"public", "default", "default user", "all users", "defaultuser0", "wdagutilityaccount", "lost+found"}
SYSTEM_FILES = {"desktop.ini", "thumbs.db", "ntuser.dat", ".ds_store", "$recycle.bin", "system volume information"}
BROWSERS = {
    "Chrome": ["AppData/Local/Google/Chrome/User Data", ".config/google-chrome",
               ".var/app/com.google.Chrome/config/google-chrome"],
    "Edge": ["AppData/Local/Microsoft/Edge/User Data", ".config/microsoft-edge",
             ".var/app/com.microsoft.Edge/config/microsoft-edge"],
    "Brave": ["AppData/Local/BraveSoftware/Brave-Browser/User Data", ".config/BraveSoftware/Brave-Browser",
              ".var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser"],
    "Vivaldi": ["AppData/Local/Vivaldi/User Data", ".config/vivaldi"],
    "Chromium": ["AppData/Local/Chromium/User Data", ".config/chromium",
                 ".var/app/org.chromium.Chromium/config/chromium"],
    "Opera": ["AppData/Roaming/Opera Software/Opera Stable", "AppData/Roaming/Opera Software/Opera GX Stable",
              ".config/opera"],
}
FIREFOX = ["AppData/Roaming/Mozilla/Firefox/Profiles", ".mozilla/firefox", ".config/mozilla/firefox",
           ".var/app/org.mozilla.firefox/.mozilla/firefox", ".var/app/org.mozilla.firefox/config/mozilla/firefox"]
UNIT = "myos-bring-files.service"
ROOM_TO_KEEP = 3 * 10**9
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "myos", "bring-files.json")


def say(thing):
    print(json.dumps(thing), flush=True)


# --- drives ---

def drives():
    fields = "PATH,FSTYPE,LABEL,PARTLABEL,SIZE,MOUNTPOINTS,TYPE,RM,PARTTYPENAME"
    listed = json.loads(subprocess.run(["lsblk", "--json", "--bytes", "-o", fields], capture_output=True, check=True, timeout=30).stdout)
    found = []

    def look(device):
        for part in device.get("children") or []:
            look(part)
        kind = device.get("fstype") or ""
        mounted = [m for m in device.get("mountpoints") or [] if m]
        ours = any(not m.startswith(("/run/media/", "/media/", "/mnt/")) for m in mounted)
        what = (device.get("parttypename") or "").lower()
        if ours or kind not in ("ntfs", "BitLocker", "btrfs", "ext4", "xfs"):
            return
        if kind == "ntfs" and ("recovery" in what or (device.get("size") or 0) < 5 * 10**8 and not device.get("rm")):
            return  # small ones that Windows keeps for itself
        if kind != "ntfs" and device.get("size", 0) < 4 * 10**9 and device.get("type") == "part" and not mounted:
            return  # the start files of another Linux
        found.append({
            "device": device["path"], "size": device.get("size") or 0, "locked": kind == "BitLocker",
            "windows": kind in ("ntfs", "BitLocker"), "name": device.get("label") or device.get("partlabel") or "",
            "stick": bool(device.get("rm")), "at": mounted[0] if mounted else ""})

    for device in listed["blockdevices"]:
        look(device)
    # The likely one first: Windows, then the biggest.
    return sorted(found, key=lambda d: (not d["windows"], -d["size"]))


def open_drive(device):
    if not re.fullmatch(r"/dev/[A-Za-z0-9_/.+-]+", device):
        raise ValueError(device)
    known = [d for d in drives() if d["device"] == device]
    if not known:
        return {"error": "gone"}
    if known[0]["locked"]:
        return {"error": "locked"}
    place = known[0]["at"]
    if not place:
        # Asks for the password when it is a drive inside the PC.
        done = subprocess.run(["udisksctl", "mount", "--block-device", device, "--options", "ro"], capture_output=True, text=True, timeout=300)
        match = re.search(r" at (/.+?)\.?\s*$", done.stdout)
        if done.returncode or not match:
            print(done.stderr, file=sys.stderr)
            return {"error": "refused" if "NotAuthorized" in done.stderr else "broken"}
        place = match.group(1)
    return {"people": people(place)}


def people(place):
    """The homes on a drive: C:\\Users\\Name, /home/name, or name when /home has its own drive."""
    found = []
    for folder, windows in (("Users", True), ("home", False), ("@home", False), ("root/home", False), ("", False)):
        base = os.path.join(place, folder) if folder else place
        try:
            names = sorted(os.listdir(base))
        except OSError:
            continue
        for name in names:
            home = os.path.join(base, name)
            if name.lower() in NOT_PEOPLE or name.startswith((".", "$")) or os.path.islink(home) or not os.path.isdir(home):
                continue
            try:
                inside = set(os.listdir(home))
            except OSError:
                if folder and not windows:
                    found.append({"home": home, "name": name, "windows": windows, "closed": True})
                continue
            if {"Documents", "Desktop", "AppData"} & inside if windows else {".config", ".bashrc", ".local"} & inside:
                found.append({"home": home, "name": name, "windows": windows, "closed": False})
        if found:
            break
    return found


# --- what is there ---

def linux_folder(home, key):
    """The folder a Linux home uses for this, in whatever language."""
    try:
        with open(os.path.join(home, ".config", "user-dirs.dirs"), encoding="utf-8", errors="surrogateescape") as file:
            match = re.search(rf'^XDG_{LINUX_KEYS[key]}_DIR="\$HOME/([^"]*)"', file.read(), re.M)
    except (OSError, KeyError):
        match = None
    if match and match.group(1).strip("/") and ".." not in match.group(1).split("/"):
        return os.path.join(home, match.group(1).strip("/"))
    return os.path.join(home, key)


def source_of(home, key):
    if key == "OneDrive":  # "OneDrive - Name of the company" at work
        found = sorted(p for p in glob.glob(os.path.join(glob.escape(home), "OneDrive*")) if os.path.isdir(p) and not os.path.islink(p))
        return found[0] if found else os.path.join(home, key)
    windows = os.path.isdir(os.path.join(home, "AppData"))
    return os.path.join(home, key) if windows else linux_folder(home, key)


def files_in(folder):
    """Everything below a folder: (path from there, information, cannot be read here)."""
    waiting = [""]
    while waiting:
        inside = waiting.pop()
        try:
            entries = sorted(os.scandir(os.path.join(folder, inside)), key=lambda e: e.name)
        except OSError:
            if inside:
                yield inside, None, True
            continue
        for entry in entries:
            if entry.name.lower() in SYSTEM_FILES or entry.name.startswith("~$"):
                continue
            path = os.path.join(inside, entry.name)
            try:
                info = entry.stat(follow_symlinks=False)
            except OSError:
                yield path, None, True
                continue
            if stat.S_ISDIR(info.st_mode):
                waiting.append(path)
            elif stat.S_ISREG(info.st_mode):
                yield path, info, False
            elif stat.S_ISLNK(info.st_mode):
                # Links to somewhere else are left out. A file that is only in OneDrive looks like a broken link.
                try:
                    online = "reparse" in os.readlink(os.path.join(folder, path))
                except OSError:
                    online = True
                if online:
                    yield path, None, True


def count(home):
    for key in FOLDERS:
        folder = source_of(home, key)
        files = size = unreadable = 0
        if os.path.isdir(folder) and not os.path.islink(folder):
            for _path, info, bad in files_in(folder):
                if bad:
                    unreadable += 1
                else:
                    files += 1
                    size += info.st_size
        if files or unreadable:
            say({"what": key, "files": files, "size": size, "unreadable": unreadable})
    marks = bookmarks(home)
    if marks:
        say({"what": "Bookmarks", "files": sum(total(tree) for _name, tree in marks), "size": 0, "unreadable": 0,
             "from": [name for name, _tree in marks]})
    say({"what": "", "free": shutil.disk_usage(os.path.expanduser("~")).free - ROOM_TO_KEEP})


# --- bookmarks: a tree is {"bar": [...], "other": [...]}, an entry is (name, address) or (name, [entries]) ---

def total(tree):
    def entries(some):
        return sum(entries(e[1]) if isinstance(e[1], list) else 1 for e in some)
    return entries(tree["bar"]) + entries(tree["other"])


def wanted(address):
    return isinstance(address, str) and address.lower().startswith(("http://", "https://", "ftp://"))


def chrome_bookmarks(file):
    if os.path.getsize(file) > 50 * 10**6:
        return None
    with open(file, encoding="utf-8", errors="replace") as opened:
        roots = json.load(opened).get("roots", {})

    def entries(node, depth=0):
        some = []
        for child in node.get("children") or []:
            if child.get("type") == "folder" and depth < 40:
                some.append((str(child.get("name", "")), entries(child, depth + 1)))
            elif wanted(child.get("url")):
                some.append((str(child.get("name", "")), child["url"]))
        return some
    return {"bar": entries(roots.get("bookmark_bar") or {}), "other": entries(roots.get("other") or {}) + entries(roots.get("synced") or {})}


def firefox_bookmarks(file):
    with tempfile.TemporaryDirectory() as folder:  # opening it where it is would write next to it
        for end in ("", "-wal"):
            if os.path.exists(file + end):
                shutil.copyfile(file + end, os.path.join(folder, "places.sqlite" + end))
        data = sqlite3.connect(os.path.join(folder, "places.sqlite"))
        try:
            rows = data.execute("SELECT b.id, b.parent, b.type, b.title, b.guid, p.url FROM moz_bookmarks b "
                                "LEFT JOIN moz_places p ON p.id = b.fk ORDER BY b.parent, b.position").fetchall()
        finally:
            data.close()
    children, by_guid = {}, {}
    for number, parent, kind, title, guid, url in rows:
        by_guid[guid] = number
        children.setdefault(parent, []).append((number, kind, title or "", url))

    def entries(parent, depth=0):
        some = []
        for number, kind, title, url in children.get(parent, []):
            if kind == 2 and depth < 40:
                some.append((title, entries(number, depth + 1)))
            elif kind == 1 and wanted(url):
                some.append((title or url, url))
        return some

    def root(guid):
        return entries(by_guid[guid]) if guid in by_guid else []
    return {"bar": root("toolbar_____"), "other": root("menu________") + root("unfiled_____") + root("mobile______")}


def bookmarks(home):
    """[(browser, tree)] of everything with at least one bookmark in it."""
    found = []
    where = [(name, os.path.join(home, place), "Bookmarks", chrome_bookmarks) for name, places in BROWSERS.items() for place in places]
    where += [("Firefox", os.path.join(home, place), "places.sqlite", firefox_bookmarks) for place in FIREFOX]
    for name, place, file_name, read in where:
        for file in sorted(glob.glob(os.path.join(glob.escape(place), file_name)) + glob.glob(os.path.join(glob.escape(place), "*", file_name))):
            try:
                tree = read(file)
            except (OSError, ValueError, AttributeError, TypeError, sqlite3.Error, RecursionError) as problem:
                print(f"{file}: {problem}", file=sys.stderr)
                continue
            if tree and total(tree):
                found.append((name, without_the_makers_own(tree)))
    return [(name, tree) for name, tree in found if total(tree)]


def without_the_makers_own(tree):
    """Firefox comes with a few bookmarks about itself."""
    def own(entries):
        some = []
        for name, what in entries:
            if isinstance(what, list):
                inside = own(what)
                if inside or not what:
                    some.append((name, inside))
            elif not re.match(r"https?://([a-z]+\.)*(mozilla\.org|firefox\.com)(/|$)", what):
                some.append((name, what))
        return some
    return {"bar": own(tree["bar"]), "other": own(tree["other"])}


def as_page(found):
    """The kind of file every browser can read. With one browser, its bar stays the bar."""
    lines = []

    def write(entries, depth):
        for name, what in entries:
            space = "    " * depth
            if isinstance(what, list):
                lines.append(f"{space}<DT><H3>{html.escape(name or 'Folder')}</H3>\n{space}<DL><p>")
                write(what, depth + 1)
                lines.append(f"{space}</DL><p>")
            else:
                lines.append(f'{space}<DT><A HREF="{html.escape(what)}">{html.escape(name or what)}</A>')

    bar = [e for _n, tree in found for e in tree["bar"]] if len(found) == 1 else [(name, tree["bar"]) for name, tree in found if tree["bar"]]
    other = [e for _n, tree in found for e in tree["other"]] if len(found) == 1 else [(name, tree["other"]) for name, tree in found if tree["other"]]
    lines += ["<!DOCTYPE NETSCAPE-Bookmark-file-1>", '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
              "<TITLE>Bookmarks</TITLE>", "<H1>Bookmarks Menu</H1>", "<DL><p>",
              '    <DT><H3 PERSONAL_TOOLBAR_FOLDER="true">Bookmarks Toolbar</H3>', "    <DL><p>"]
    write(bar, 2)
    lines += ["    </DL><p>", '    <DT><H3 UNFILED_BOOKMARKS_FOLDER="true">Other Bookmarks</H3>', "    <DL><p>"]
    write(other, 2)
    lines += ["    </DL><p>", "</DL><p>", ""]
    return "\n".join(lines)


def our_firefox():
    """The folder with this person's settings of Firefox here, the one used last."""
    home = os.path.expanduser("~")
    found = [f for place in FIREFOX[3:] for f in glob.glob(os.path.join(home, place, "*", "prefs.js"))]
    return os.path.dirname(max(found, key=os.path.getmtime)) if found else None


def firefox_runs():
    done = subprocess.run(["flatpak", "ps", "--columns=application"], capture_output=True, text=True, timeout=30, check=False)
    return "org.mozilla.firefox" in done.stdout


def give_to_firefox(page):
    """Firefox reads a page with bookmarks at its next start when told to. That replaces what it has, so only when that
    is nothing. Returns whether it will."""
    if not os.path.isdir("/var/lib/flatpak/app/org.mozilla.firefox") or firefox_runs():
        return False
    if not our_firefox():  # never used here. It makes its folder at the first start.
        first = subprocess.Popen(["flatpak", "run", "org.mozilla.firefox", "--headless", "about:blank"],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(60):
            time.sleep(1)
            if our_firefox() and os.path.exists(os.path.join(our_firefox(), "places.sqlite")):
                time.sleep(5)
                break
        subprocess.run(["flatpak", "kill", "org.mozilla.firefox"], timeout=30, check=False)
        first.wait(30)
    folder = our_firefox()
    if not folder:
        return False
    places = os.path.join(folder, "places.sqlite")
    try:
        if os.path.exists(places) and total(without_the_makers_own(firefox_bookmarks(places))):
            return False
        with open(os.path.join(folder, "bookmarks.html"), "w", encoding="utf-8") as file:
            file.write(page)
        # In this file and not in "user.js": Firefox switches it off again by itself, so it happens once.
        with open(os.path.join(folder, "prefs.js"), "a", encoding="utf-8") as file:
            file.write('user_pref("browser.places.importBookmarksHTML", true);\n')
    except (OSError, sqlite3.Error) as problem:
        print(f"Firefox: {problem}", file=sys.stderr)
        return False
    return True


# --- copying ---

class Full(Exception):
    pass


class Gone(Exception):
    pass


class Copier:
    def __init__(self, home, keys):
        self.home, self.keys = home, keys
        self.windows = os.path.isdir(os.path.join(home, "AppData"))
        self.mark = "from Windows" if self.windows else "from the other PC"
        self.now = {"state": "counting", "size": 0, "total": 0, "files": 0, "copied": 0, "same": 0, "failed": 0, "online": 0,
                    "bookmarks": 0, "firefox": False, "folder": ""}
        self.told = 0.0
        self.problems = []

    def tell(self, force=False, **news):
        self.now.update(news)
        if force or time.monotonic() - self.told > 0.5:
            self.told = time.monotonic()
            os.makedirs(os.path.dirname(STATE), mode=0o700, exist_ok=True)
            with open(STATE + ".new", "w", encoding="utf-8") as file:
                json.dump(self.now, file)
            os.replace(STATE + ".new", STATE)

    def here(self, key):
        return os.path.join(os.path.expanduser("~"), "OneDrive") if key == "OneDrive" else linux_folder(os.path.expanduser("~"), key)

    def other_name(self, path, number):
        stem, end = os.path.splitext(path)
        return f"{stem} ({self.mark}{'' if number == 1 else f' {number}'}){end}"

    def folder_for(self, target, inside):
        """The folder here that belongs to one there. Differs only when a name is too long or a file has that name."""
        path = target
        for name in inside.split("/") if inside else []:
            path = os.path.join(path, short(name))
            number = 0
            whole = path
            while os.path.lexists(path) and not os.path.isdir(path):
                number += 1
                path = self.other_name(whole, number)
        os.makedirs(path, exist_ok=True)
        return path

    def copy_file(self, source, folder, info):
        name = short(os.path.basename(source))
        target = first = os.path.join(folder, name)
        number = 0
        while os.path.lexists(target):
            there = os.lstat(target)
            if stat.S_ISREG(there.st_mode) and there.st_size == info.st_size and abs(there.st_mtime - info.st_mtime) < 2.5:
                return False
            number += 1
            target = self.other_name(first, number)
        half = os.path.join(folder, f".myos-half-{os.getpid()}")
        try:
            with open(source, "rb") as old, open(half, "wb") as new:
                while piece := old.read(4 * 1024 * 1024):
                    new.write(piece)
                    self.tell(size=self.now["size"] + len(piece))
            os.utime(half, ns=(info.st_atime_ns, info.st_mtime_ns))
            os.rename(half, target)
        except OSError:
            if os.path.exists(half):
                os.unlink(half)
            raise
        return True

    def run(self):
        self.tell(True)
        jobs = []
        for key in self.keys:
            folder = source_of(self.home, key)
            if key != "Bookmarks" and os.path.isdir(folder) and not os.path.islink(folder):
                for path, info, bad in files_in(folder):
                    if bad:
                        self.now["online" if key == "OneDrive" else "failed"] += 1
                        self.problems.append(f"{key}/{path}: not on that drive, or it cannot be read")
                    else:
                        jobs.append((key, folder, path, info))
        self.tell(True, state="copying", total=sum(j[3].st_size for j in jobs), files=len(jobs))
        for key, folder, path, info in jobs:
            before = self.now["size"]
            try:
                self.now["copied" if self.copy_file(os.path.join(folder, path), self.folder_for(self.here(key), os.path.dirname(path)), info) else "same"] += 1
            except OSError as problem:
                if problem.errno in (errno.ENOSPC, errno.EDQUOT):
                    raise Full from problem
                if not os.path.isdir(self.home):
                    raise Gone from problem
                self.now["failed"] += 1
                self.problems.append(f"{key}/{path}: {problem.strerror}")
            self.tell(size=before + info.st_size, folder=key)
        if "Bookmarks" in self.keys:
            self.bring_bookmarks()

    def bring_bookmarks(self):
        found = bookmarks(self.home)
        if not found:
            return
        self.tell(True, state="bookmarks")
        page = as_page(found)
        documents = self.here("Documents")
        os.makedirs(documents, exist_ok=True)
        with open(os.path.join(documents, f"Bookmarks {self.mark}.html"), "w", encoding="utf-8", errors="replace") as file:
            file.write(page)
        self.now["bookmarks"] = sum(total(tree) for _name, tree in found)
        self.now["firefox"] = give_to_firefox(page)


def short(name):
    """Windows allows names of 255 letters. Here it is 255 bytes, and "ã" is two."""
    whole = os.fsencode(name)
    if len(whole) <= 220:
        return name
    stem, end = os.path.splitext(name)
    if len(os.fsencode(end)) > 20:
        stem, end = name, ""
    # Two long names can begin the same, so a few signs that belong to the whole name go in.
    return os.fsencode(stem)[:180].decode("utf-8", "ignore") + "~" + hashlib.sha256(whole).hexdigest()[:8] + end


def words(*parts):
    """Our texts in the language of the desktop."""
    return subprocess.run(["/usr/libexec/myos/words", *parts], capture_output=True, text=True, timeout=30, check=False).stdout.strip() or parts[0]


def copy(home, keys):
    copier = Copier(home, keys)
    end = "done"
    try:
        copier.run()
    except Full:
        end = "full"
    except Gone:
        end = "gone"
    if copier.problems:
        file = os.path.join(os.path.expanduser("~"), f"Files that did not come over ({copier.mark}).txt")
        with open(file, "w", encoding="utf-8", errors="replace") as out:
            out.write("\n".join(copier.problems) + "\n")
    copier.tell(True, state=end)
    now = copier.now
    count = now["copied"] + now["same"]
    try:
        locale.setlocale(locale.LC_NUMERIC, "")
    except locale.Error:
        pass
    files = words("1 file") if count == 1 else words("%1 files", f"{count:n}")
    title, text = {
        "done": ("Your files are here", words("%1 came over. Nothing changed on the old drive.", files)),
        "full": ("This drive is full", "Not everything came over. Nothing is lost: it is still on the old drive."),
        "gone": ("The old drive is gone", "Plug it in again and start over. What is here already is skipped."),
    }[end]
    subprocess.run(["/usr/libexec/myos/tell", "Bring my files over", title, text, "--icon=org.myos.bring"], timeout=90, check=False)
    # Close the drive again, so it can be pulled out.
    place = subprocess.run(["findmnt", "-no", "SOURCE", "--target", home], capture_output=True, text=True, timeout=30, check=False).stdout.strip()
    if place.startswith("/dev/") and home.startswith("/run/media/"):
        subprocess.run(["udisksctl", "unmount", "--block-device", place.split("[")[0]], timeout=60, check=False, stdout=subprocess.DEVNULL)


def state():
    try:
        with open(STATE, encoding="utf-8") as file:
            now = json.load(file)
    except (OSError, ValueError):
        return {"state": "none"}
    if now["state"] in ("counting", "copying", "bookmarks"):
        runs = subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT], timeout=30, check=False).returncode == 0
        if not runs:
            now["state"] = "stopped"
    return now


def start(home, keys):
    os.makedirs(os.path.dirname(STATE), mode=0o700, exist_ok=True)
    with open(STATE, "w", encoding="utf-8") as file:
        json.dump({"state": "counting"}, file)
    # Not in the window's own process, and the PC stays awake until it is done.
    subprocess.run(["systemd-run", "--user", "--quiet", "--collect", f"--unit={UNIT}", "--nice=10", "--property=IOSchedulingClass=best-effort",
                    "--property=IOSchedulingPriority=7", "systemd-inhibit", "--what=sleep", "--who=Bring my files over", "--why=Copying files",
                    "/usr/bin/python3", "-I", os.path.realpath(__file__), "copy", home, *keys], check=True, timeout=30)


def main(command, *rest):
    if command == "drives" and not rest:
        say(drives())
    elif command == "open" and len(rest) == 1:
        say(open_drive(rest[0]))
    elif command == "count" and len(rest) == 1:
        count(rest[0])
    elif command in ("start", "copy") and len(rest) > 1 and os.path.isdir(rest[0]) and set(rest[1:]) <= {*FOLDERS, "Bookmarks"}:
        (start if command == "start" else copy)(rest[0], rest[1:])
    elif command == "state" and not rest:
        say(state())
    elif command == "stop" and not rest:
        subprocess.run(["systemctl", "--user", "stop", UNIT], timeout=30, check=False)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(*sys.argv[1:] or [""])
