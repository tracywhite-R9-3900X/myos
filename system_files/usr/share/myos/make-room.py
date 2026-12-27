#!/usr/bin/python3
"""What fills the drive, and making room on it. For the window "Make room".

make-room.py look          what takes the most room, as JSON
make-room.py bin           empty the bin for good
make-room.py leftovers     delete the copies that apps keep to be faster. They make new ones when they need them
make-room.py delete FILE   put one of the big files in the bin
make-room.py show FILE     show it in the file manager

It only looks at what belongs to this person. The system cleans up after itself: old versions, and what apps left behind.
"""
import heapq
import json
import os
import shutil
import stat
import subprocess
import sys
import time

HOME = os.path.realpath(os.path.expanduser("~"))
DATA = os.path.join(HOME, ".local/share")
BIN = os.path.join(DATA, "Trash")
APPS = os.path.join(HOME, ".var/app")
WINDOWS = os.path.join(DATA, "myos/windows")
GAMES = {"steam": ("com.valvesoftware.Steam", [os.path.join(APPS, "com.valvesoftware.Steam", inside, "steamapps/common") for inside in (".local/share/Steam", "data/Steam")]),
         "heroic": ("com.heroicgameslauncher.hgl", [os.path.join(HOME, "Games/Heroic")])}
# Without these, games stutter until they are made again. And Spotify keeps songs for offline here.
KEEP = {"mesa_shader_cache", "mesa_shader_cache_db", "mesa_shader_cache_sf", "nvidia", "nv", "radv_builtin_shaders", "spotify"}
BIG = 200 * 10**6
PATIENCE = 60  # seconds. A slow drive with millions of files: then it says what it found so far


def folder(place, name):
    """The folder of the desktop, whatever it is called in this language."""
    done = subprocess.run(["xdg-user-dir", name], capture_output=True, text=True, timeout=10, check=False).stdout.strip()
    return os.path.realpath(done) if done and os.path.realpath(done) != HOME else place


def running():
    done = subprocess.run(["flatpak", "ps", "--columns=application"], capture_output=True, text=True, timeout=20, check=False)
    return set(done.stdout.split()) if done.returncode == 0 else None


def leftovers():
    """Folders that can go: small pictures of files, and what apps that are closed keep to be faster."""
    found = [os.path.join(HOME, ".cache/thumbnails")]
    open_now = running()
    if open_now is None:
        return found
    for app in list_folder(APPS):
        if app.name not in open_now:
            found += [e.path for e in list_folder(os.path.join(app.path, "cache")) if e.name not in KEEP]
    return found


def list_folder(place):
    try:
        with os.scandir(place) as entries:
            return sorted(entries, key=lambda e: e.name)
    except OSError:
        return []


def walk(marks, visit):
    """Adds up sizes. "marks" are folders: each gets the sum of everything in it. The same file is never counted twice."""
    sums = dict.fromkeys(marks, 0)
    end, seen, home = time.monotonic() + PATIENCE, set(), os.stat(HOME).st_dev
    todo, whole = [(HOME, ())], True
    while todo:
        if time.monotonic() > end:
            whole = False
            break
        place, inside = todo.pop()
        if place in sums:
            inside = (*inside, place)
        try:
            with os.scandir(place) as entries:
                for entry in entries:
                    try:
                        info = entry.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    if stat.S_ISDIR(info.st_mode):
                        if info.st_dev == home:
                            todo.append((entry.path, inside))
                        continue
                    if info.st_nlink > 1:
                        if info.st_ino in seen:
                            continue
                        seen.add(info.st_ino)
                    size = info.st_blocks * 512
                    for mark in inside:
                        sums[mark] += size
                    if entry.path in sums:
                        sums[entry.path] += size
                    if size >= BIG and stat.S_ISREG(info.st_mode):
                        visit(entry.path, size, info.st_mtime)
        except OSError:
            continue
    return sums, whole


def apps():
    """The apps with what they take. Parts they share with others are not counted."""
    done = subprocess.run(["flatpak", "list", "--app", "--columns=name,size"], capture_output=True, text=True, timeout=30, check=False, env={**os.environ, "LC_ALL": "C.UTF-8"})
    found = []
    for line in done.stdout.splitlines():
        name, _, size = line.rpartition("\t")
        number, _, unit = size.replace("\u00a0", " ").strip().partition(" ")
        try:
            found.append({"name": name, "size": int(float(number) * {"bytes": 1, "kB": 1e3, "MB": 1e6, "GB": 1e9}.get(unit, 0))})
        except ValueError:
            continue
    return sorted(found, key=lambda a: -a["size"])


def look():
    downloads = folder(os.path.join(HOME, "Downloads"), "DOWNLOAD")
    games = {key: [g for place in places for g in list_folder(place) if g.is_dir(follow_symlinks=False)] for key, (_, places) in GAMES.items()}
    extra = leftovers()
    big = []

    def visit(path, size, changed):
        inside = os.path.relpath(path, HOME)
        # Hidden folders belong to apps. Deleting something there would break them, and games are deleted in Steam.
        if any(part.startswith(".") for part in inside.split("/")) or not path.isprintable() or any(path.startswith(p + "/") for _, places in GAMES.values() for p in places):
            return
        heapq.heappush(big, (size, path, changed))
        if len(big) > 12:
            heapq.heappop(big)

    marks = {BIN, downloads, WINDOWS, *extra, *(g.path for found in games.values() for g in found)}
    sums, whole = walk(marks, visit)
    rows = [{"what": "bin", "size": sums[BIN], "names": [{"name": e.name, "size": 0} for e in list_folder(os.path.join(BIN, "files"))[:4]]},
            {"what": "downloads", "size": sums[downloads], "names": []},
            {"what": "leftovers", "size": sum(sums[e] for e in extra), "names": []},
            {"what": "windows", "size": sums[WINDOWS], "names": []}]
    for key, found in games.items():
        names = sorted(({"name": g.name, "size": sums[g.path]} for g in found if sums[g.path]), key=lambda g: -g["size"])
        rows.append({"what": key, "size": sum(g["size"] for g in names), "names": names[:4]})
    installed = apps()
    rows.append({"what": "apps", "size": sum(a["size"] for a in installed), "names": installed[:4]})
    rows = [r for r in rows if r["size"] >= (10**6 if r["what"] == "bin" else 10**8)]
    drive = shutil.disk_usage(HOME)
    return {"size": drive.used + drive.free, "free": drive.free, "whole": whole, "rows": sorted(rows, key=lambda r: -r["size"]), "downloads": downloads,
            "files": [{"path": p, "name": os.path.basename(p), "folder": os.path.relpath(os.path.dirname(p), HOME), "size": s, "changed": int(c)}
                      for s, p, c in sorted(big, reverse=True)]}


def clean():
    for place in leftovers():
        if os.path.isdir(place) and not os.path.islink(place):
            shutil.rmtree(place, ignore_errors=True)
        elif os.path.lexists(place):
            os.unlink(place)


def mine(path):
    """Only what "look" can have shown: a normal file of this person, not in a hidden folder."""
    inside = os.path.relpath(os.path.join(os.path.realpath(os.path.dirname(path)), os.path.basename(path)), HOME)
    if inside.startswith("..") or any(part.startswith(".") for part in inside.split("/")) or os.path.islink(path) or not os.path.isfile(path):
        sys.exit("not one of the files here")
    return path


if __name__ == "__main__":
    task = sys.argv[1]
    if task == "look":
        print(json.dumps(look()).encode("utf-8", "replace").decode())
    elif task == "bin":
        sys.exit(subprocess.run(["gio", "trash", "--empty"], timeout=900, check=False).returncode)
    elif task == "leftovers":
        clean()
    elif task == "delete":
        sys.exit(subprocess.run(["gio", "trash", "--", mine(sys.argv[2])], timeout=300, check=False).returncode)
    elif task == "show":
        # Started by the desktop, so it stays open when this window closes.
        sys.exit(subprocess.run(["niri", "msg", "action", "spawn", "--", "gio", "open", os.path.dirname(mine(sys.argv[2]))], timeout=20, check=False).returncode)
