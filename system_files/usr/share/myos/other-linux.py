#!/usr/bin/python3 -I
"""Prints an entry for the start menu for every other Linux on this PC. windows-start puts them into the menu.

On a modern PC, every system keeps its own start program in a small partition, and the entry starts that one. If ours took its place, the
entry reads the other system's own menu. On an old PC there is only one place for a start program, the first bytes of the drive. Next to
another Linux on the same drive, that is ours now, so without an entry here the other one could never start again. Its own start program
(GRUB) is also a normal file in its system, and ours can start that file.

It only reads. Names come from other systems, so nothing but letters, digits and a few signs gets into the menu.
"""
import glob, json, os, re, subprocess, sys, tempfile

LINUX = {"btrfs": "btrfs", "ext4": "ext2", "ext3": "ext2", "ext2": "ext2", "xfs": "xfs"}  # what we can look into: GRUB's name for it
LOCKED = {"crypto_LUKS", "LVM2_member", "zfs_member", "bcachefs", "f2fs", "linux_raid_member"}  # maybe a system, but we cannot look
READ_ONLY = {"btrfs": "ro,rescue=nologreplay,subvolid=5", "xfs": "ro,norecovery", "vfat": "ro", "ext2": "ro"}  # even a crashed system stays as it is
EFI = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
# The first one that is there. shim comes first: it is the one that works with Secure Boot.
LOADERS = ("shimx64.efi", "grubx64.efi", "systemd-bootx64.efi", "limine_x64.efi", "limine.efi", "refind_x64.efi", "bootx64.efi")
INSIDE = ("", "@/", "root/", "@rootfs/")  # where a system can be in its partition. The others are parts of btrfs.


def run(*command):
    return subprocess.run(command, capture_output=True, text=True, timeout=60).stdout.strip()


def partitions():
    keys = "PATH,RM,FSTYPE,UUID,PARTTYPE,PKNAME"
    found = json.loads(run("lsblk", "-J", "--list", "-o", keys) or "{}").get("blockdevices", [])
    return [{k: v if v is not None else "" for k, v in p.items()} for p in found]


def ours():
    """The UUIDs of our own partitions, and our drive."""
    uuids = {run("findmnt", "-no", "UUID", "-T", at).split("\n")[0] for at in ("/sysroot", "/boot", "/var")} - {""}
    return uuids, {p["pkname"] for p in partitions() if p["uuid"] in uuids}


class Open:
    """Looks into a partition for a moment."""

    def __init__(self, part):
        self.part, self.at, self.own = part, None, False

    def __enter__(self):
        kind = self.part["fstype"]
        self.at = run("findmnt", "-nro", "TARGET", "--source", self.part["path"]).split("\n")[0] or None
        if not self.at or kind == "btrfs":
            # Of btrfs, often only a part such as "@" is open. The start menu needs the paths from the very top.
            options = READ_ONLY.get(kind, "ro,noload") if not self.at else "ro,subvolid=5"
            self.at, self.own = tempfile.mkdtemp(dir="/run"), True
            done = subprocess.run(["mount", "-t", kind, "-o", options, self.part["path"], self.at], capture_output=True)
            if done.returncode:
                os.rmdir(self.at)
                self.at, self.own = None, False
        return self.at

    def __exit__(self, *_):
        if self.own:
            subprocess.run(["umount", self.at], capture_output=True)
            os.rmdir(self.at)


def clean(text, limit=40):
    return re.sub(r" +", " ", re.sub(r"[^A-Za-z0-9 ._()+-]", "", text)).strip()[:limit].strip()


def about(at, inside):
    """Name and short name of the system in there, or nothing."""
    releases = [f"{at}/{inside}{f}" for f in ("usr/lib/os-release", "etc/os-release")]
    releases += sorted(glob.glob(f"{glob.escape(at)}/{inside}ostree/deploy/*/deploy/*.[0-9]/usr/lib/os-release"), key=os.path.getmtime, reverse=True)
    for file in releases:
        # A link such as /etc/os-release could lead out of there, into our own system.
        if not os.path.isfile(file) or not os.path.realpath(file).startswith(os.path.realpath(at) + "/"):
            continue
        with open(file, encoding="utf-8", errors="replace") as f:
            facts = dict(line.strip().split("=", 1) for line in f.read(20000).split("\n") if "=" in line and not line.startswith("#"))
        name = clean(facts.get("PRETTY_NAME", "").strip("\"'")) or clean(facts.get("NAME", "").strip("\"'"))
        if name:
            return {"name": name, "id": clean(facts.get("ID", "").strip("\"'")).lower()}
    return None


def look(parts, own, own_drives, modern, open_part=Open):
    """What is there: systems, start programs, menus, and whether something is locked."""
    systems, loaders, menus, locked, seen = [], [], [], False, set(own)
    for part in parts:
        uuid = part["uuid"]
        if part["rm"] or not re.fullmatch(r"[0-9A-Fa-f-]+", uuid) or uuid in seen:
            continue
        seen.add(uuid)  # btrfs over two drives shows up twice
        if modern and part["parttype"].lower() == EFI and part["fstype"] == "vfat":
            with open_part(part) as at:
                for folder in sorted(glob.glob(f"{glob.escape(at)}/[Ee][Ff][Ii]/*/")) if at else []:
                    name = os.path.basename(folder.rstrip("/"))
                    if name.lower() in ("boot", "microsoft") or (name.lower() == "fedora" and part["pkname"] in own_drives):
                        continue  # not a system of its own, has its own entry, or is ours
                    files = {f.lower(): f for f in os.listdir(folder)}
                    first = next((files[f] for f in LOADERS if f in files), None)
                    path = folder[len(at):] + (first or "")
                    if first and re.fullmatch(r"[A-Za-z0-9 ._/-]+", path):
                        loaders.append({"uuid": uuid, "path": path, "folder": name.lower()})
        elif part["fstype"] in LINUX:
            with open_part(part) as at:
                for inside in INSIDE if at else ():
                    system = about(at, inside)
                    if system:
                        systems.append({**system, "uuid": uuid, "inside": inside})
                    # With a partition of its own for /boot, there is no "boot/" in front.
                    for folder in ("boot/grub", "boot/grub2", "grub", "grub2"):
                        place = {"uuid": uuid, "inside": inside, "path": f"/{inside}{folder}", "module": LINUX[part["fstype"]]}
                        if not modern and os.path.isfile(f"{at}{place['path']}/i386-pc/core.img"):
                            loaders.append({**place, "path": f"{place['path']}/i386-pc/core.img", "folder": ""})
                        elif modern and os.path.isfile(f"{at}{place['path']}/grub.cfg"):
                            menus.append(place)
        elif part["fstype"] in LOCKED:
            locked = True
    return systems, loaders, menus, locked


def entries(systems, loaders, menus, locked, modern):
    """[(name, lines for GRUB)]. Pairs what starts a system with the system."""
    left, found = list(systems), []

    def take(match):
        for system in left:
            if match(system):
                left.remove(system)
                return system["name"]
        return None

    waiting = []
    for loader in loaders:
        name = take(lambda s: s["uuid"] == loader["uuid"] and s["inside"] == loader["inside"]) if not modern else \
            take(lambda s: s["id"] and s["id"] in (loader["folder"], loader["folder"].split("-")[0]))
        if name:
            found.append((name, loader))
        else:
            waiting.append(loader)
    for loader in waiting:
        # One start program and one system that are left belong together. A start program without any system is a leftover.
        name = take(lambda s: True)
        if name or locked:
            found.append((name or "Another Linux", loader))
    for menu in menus if modern else []:
        name = take(lambda s: s["uuid"] == menu["uuid"] and s["inside"] == menu["inside"]) or \
            (take(lambda s: True) if menu["path"].count("/") == 1 else None)
        if name:
            found.append((name, {**menu, "menu": True}))

    result, used = [], set()
    for name, start in found[:6]:
        number, title = 2, name
        while title in used:
            title, number = f"{name} ({number})", number + 1
        used.add(title)
        lines = ["insmod part_gpt", "insmod part_msdos"]
        search = f"search --no-floppy --fs-uuid --set=root {start['uuid']}"
        if modern:  # Many PCs only wake up the drive they start from ("Fast Boot"). Then the others have to be woken up first.
            # After that, the drives have other numbers. GRUB forgets what it knew about the old ones after two quiet seconds.
            search = search.replace("=root ", "=found ")
            search = f"set found=\n    {search}\n    if [ -z \"${{found}}\" ]; then\n        echo 'Waking up the other drives ...'\n        connectefi pciroot\n        sleep 3\n        {search}\n    fi\n    set root=\"${{found}}\""
        if start.get("menu"):
            lines += [f"insmod {start['module']}", search, f"set prefix=($root){start['path']}", "export prefix", f"configfile {start['path']}/grub.cfg"]
        elif modern:
            lines += ["insmod fat", "insmod chain", search, f"chainloader \"{start['path']}\""]
        else:
            lines += [f"insmod {start['module']}", "insmod multiboot", search, f"multiboot {start['path']}"]
        result.append((title, lines))
    return result


def main():
    modern = os.path.isdir("/sys/firmware/efi")
    own, own_drives = ours()
    # Each entry: its name, then its lines with a space in front, then an empty line.
    for name, lines in entries(*look(partitions(), own, own_drives, modern), modern):
        print(name, *(f"    {line}" for line in lines), "", sep="\n")


if __name__ == "__main__":
    sys.exit(main())
