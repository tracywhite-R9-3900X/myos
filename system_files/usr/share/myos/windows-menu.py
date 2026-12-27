"""Puts programs that were installed inside a box in the app menu, and takes out the ones that are gone.

Usage: python3 -I windows-menu.py BOX     Prints the names of the new ones.

An installer writes shortcuts (.lnk files) for Windows' start menu and desktop. Those are inside the box, where nobody
would find them. Everything in a box was made by a program that we do not trust. So this only reads, never follows a
link out of the box, and never puts a name from in there in a command.
"""
import fcntl, hashlib, mmap, os, re, struct, subprocess, sys, unicodedata
from pathlib import Path

PROGRAMS = {".exe", ".msi", ".bat", ".cmd", ".com"}
BIGGEST = 2_000_000  # for a shortcut or an icon


def words(*parts):
    """Our texts in the language of the desktop."""
    try:
        said = subprocess.run(["/usr/libexec/myos/words", *parts], capture_output=True, text=True, timeout=30, check=False).stdout.strip()
    except OSError:
        said = ""
    return said or parts[0]


def inside(folder, windows_path):
    """The file that a path like C:\\Games\\x.exe means. Windows does not care about capitals."""
    here = folder
    for part in windows_path[3:].replace("/", "\\").split("\\"):
        if part in ("", "."):
            continue
        found = here / part
        if not found.exists():
            found = next((f for f in here.iterdir() if f.name.lower() == part.lower()), None)
        if found is None:
            return None
        here = found
    here = here.resolve()
    return here if here.is_file() and here.is_relative_to(folder) else None


OLD = ("cp1252", "utf-8", "cp1250", "cp1251")


def find(folder, raw, alphabets=OLD):
    """Old Windows text does not say in which alphabet it is. The right one is where the file exists."""
    for alphabet in alphabets:
        try:
            text = raw.decode(alphabet)
            if re.match(r"[cC]:[\\/]", text) and (file := inside(folder, text)):
                return file
        except (UnicodeDecodeError, OSError, ValueError):
            pass
    return None


def read_shortcut(data, folder):
    """Microsoft's description of the format: MS-SHLLINK. Gives the program, whether it named one, and its icon."""
    if data[:20] != bytes.fromhex("4c0000000114020000000000c000000000000046"):
        raise ValueError("not a shortcut")
    flags, icon_number = struct.unpack_from("<I", data, 20)[0], struct.unpack_from("<i", data, 56)[0]
    at, target, named, icon = 76, None, "", None
    if flags & 1:
        at += 2 + struct.unpack_from("<H", data, at)[0]
    if flags & 2:
        size, header, kind, _, start = struct.unpack_from("<5I", data, at)
        if kind & 1:
            raw = data[at + start:at + size].split(b"\0")[0]
            named, target = raw.decode("cp1252", "replace"), find(folder, raw)
        at += size
    for flag in (4, 8, 16, 32, 64):  # its description, two folders, extra words for the program, the icon
        if flags & flag:
            length = struct.unpack_from("<H", data, at)[0] * (2 if flags & 128 else 1)
            text = data[at + 2:at + 2 + length]
            at += 2 + length
            if flag == 64:
                icon = find(folder, text, ("utf-16-le",) if flags & 128 else OLD)
    return target, named, icon, icon_number


def read_icon(file, number):
    """The biggest picture of an icon, from an .ico file or from inside a program. Gives the file type and the data."""
    with file.open("rb") as opened:  # not the whole file in memory: a game can be many GB
        data = mmap.mmap(opened.fileno(), 0, access=mmap.ACCESS_READ)
    if data[:4] == b"\0\0\1\0" and len(data) < BIGGEST:
        return "ico", data[:]
    word = lambda at: struct.unpack_from("<H", data, at)[0]
    long = lambda at: struct.unpack_from("<I", data, at)[0]
    start = long(60)
    if data[:2] != b"MZ" or data[start:start + 4] != b"PE\0\0":
        raise ValueError("not a program")
    options = start + 24
    table = options + (112 if word(options) == 0x20B else 96)
    sections = [struct.unpack_from("<4I", data, options + word(start + 20) + 40 * i + 8) for i in range(word(start + 6))]

    def place(address):
        for size, begin, raw_size, raw in sections:
            if begin <= address < begin + max(size, raw_size):
                return address - begin + raw
        raise ValueError("points nowhere")

    root = place(long(table + 16))

    def children(at):
        count = word(at + 12) + word(at + 14)
        return [(long(at + 16 + 8 * i), root + (long(at + 20 + 8 * i) & 0x7FFFFFFF)) for i in range(min(count, 5000))]

    def content(at):  # below each thing is a list of languages; the first one will do
        entry = children(at)[0][1]
        begin = place(long(entry))
        return data[begin:begin + min(long(entry + 4), BIGGEST)]

    kinds = dict(children(root))
    groups = children(kinds[14])
    group = next((at for name, at in groups if name == -number), None) if number < 0 else None
    group = content(group or groups[number if 0 <= number < len(groups) else 0][1])
    pictures = [struct.unpack_from("<4B2HIH", group, 6 + 14 * i) for i in range(struct.unpack_from("<H", group, 4)[0])]
    best = max(pictures, key=lambda p: (p[0] or 256, p[5]))
    picture = content(dict(children(kinds[3]))[best[7]])
    if picture[:8] == b"\x89PNG\r\n\x1a\n":
        return "png", picture
    return "ico", struct.pack("<3H4B2H2I", 0, 1, 1, *best[:6], len(picture), 22) + picture


def shortcuts(box):
    disk = box / "prefix/drive_c"
    menu = "Microsoft/Windows/Start Menu"
    places = [disk / "ProgramData" / menu, *disk.glob(f"users/*/AppData/Roaming/{menu}"), *disk.glob("users/*/Desktop"), box / "Desktop"]
    for place in places:
        if not place.resolve().is_relative_to(box):
            continue
        for folder, folders, files in os.walk(place):
            folders[:] = sorted(f for f in folders if f.lower() != "startup")  # for things that start by themselves
            for name in sorted(files):
                file = Path(folder, name)
                if name.lower().endswith(".lnk") and not file.is_symlink() and file.stat().st_size < BIGGEST:
                    yield file


def main():
    box = Path(sys.argv[1]).resolve()
    menu = box.parent.parent / "menu"
    apps = Path.home() / ".local/share/applications"
    menu.mkdir(exist_ok=True)
    apps.mkdir(parents=True, exist_ok=True)
    fcntl.flock(os.open(menu, os.O_RDONLY), fcntl.LOCK_EX)  # one at a time; ends with this program

    for link in menu.glob("*.lnk"):  # uninstalled, or the whole box is gone
        if not link.exists():
            for file in (apps / f"myos-windows-{link.stem}.desktop", *menu.glob(f"{link.stem}.*")):
                file.unlink(missing_ok=True)

    known = {link.readlink().stem for link in menu.glob("*.lnk") if link.readlink().is_relative_to(box)}
    new, kind_of_app = [], words("Windows App")
    for file in shortcuts(box):
        key = f"{box.name}-{hashlib.sha256(bytes(file.relative_to(box))).hexdigest()[:8]}"
        # The same program is often in the start menu and on the desktop.
        if file.stem in known or (menu / f"{key}.lnk").is_symlink():
            continue
        try:
            target, named, icon, number = read_shortcut(file.read_bytes(), box / "prefix/drive_c")
        except (ValueError, struct.error, OSError):
            continue
        # A manual, a website or a folder. Those open in other programs, or not at all.
        if named and Path(named.replace("\\", "/")).suffix.lower() not in PROGRAMS:
            continue
        if named.isascii() and named and not target:  # it points to nothing. Other letters can also be a wrong guess.
            continue
        picture = "application-x-executable"
        for source, which in ((icon, number), (target, 0)):
            try:
                kind, data = read_icon(source, which)
                (menu / f"{key}.{kind}").write_bytes(data)
                picture = menu / f"{key}.{kind}"
                break
            except (ValueError, struct.error, OSError, LookupError, AttributeError):
                pass
        name = "".join(c for c in file.stem if not unicodedata.category(c).startswith("C")).replace("\\", " ").strip()[:80]
        if not name:
            continue
        known.add(file.stem)
        (menu / f"{key}.lnk").symlink_to(file)
        entry = apps / f"myos-windows-{key}.desktop"
        entry.with_suffix(".new").write_text(
            f"[Desktop Entry]\nType=Application\nName={name}\nComment={kind_of_app}\nIcon={picture}\n"
            f"Exec=/usr/bin/myos-run-exe {menu}/{key}.lnk\nTerminal=false\n", encoding="utf-8")
        entry.with_suffix(".new").rename(entry)
        new.append(name)
    # The program first, its uninstaller last.
    new.sort(key=lambda name: bool(re.search("uninst|desinst|deinst|désinst|remov", name, re.I)))
    print(", ".join(new[:3]) + (" " + words("and %1 more", str(len(new) - 3)) if len(new) > 3 else ""))


main()
