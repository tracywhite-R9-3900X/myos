#!/usr/bin/python3 -I
"""Prints an entry for the start menu for every other Linux on this PC. windows-start puts them into the menu.

On a modern PC, every system keeps its own start program in a small partition, and the entry starts that one. If ours took its place, the
entry reads the other system's own menu. On an old PC there is only one place for a start program, the first bytes of the drive. Next to
another Linux on the same drive, that is ours now, so without an entry here the other one could never start again. Its own start program
(GRUB) is also a normal file in its system, and ours can start that file. Others (Limine, Syslinux) cannot be started that way, so then the
entry starts the kernel itself, with the settings from their own menu.

It only reads. Names come from other systems, so nothing but letters, digits and a few signs gets into the menu.
"""
import glob, json, os, re, subprocess, sys, tempfile

LINUX = {"btrfs": "btrfs", "ext4": "ext2", "ext3": "ext2", "ext2": "ext2", "xfs": "xfs"}  # what we can look into: GRUB's name for it
LOCKED = {"crypto_LUKS", "LVM2_member", "zfs_member", "bcachefs", "f2fs", "linux_raid_member"}  # maybe a system, but we cannot look
READ_ONLY = {"btrfs": "ro,rescue=nologreplay,subvolid=5", "xfs": "ro,norecovery", "vfat": "ro", "ext2": "ro"}  # even a crashed system stays as it is
EFI = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
# The first one that is there. shim comes first: it is the one that works with Secure Boot.
LOADERS = ("shimx64.efi", "grubx64.efi", "systemd-bootx64.efi", "limine_x64.efi", "limine.efi", "refind_x64.efi", "bootx64.efi")
# The menus of Limine and Syslinux, from the folder that is /boot.
MENUS = ("limine.conf", "limine/limine.conf", "limine.cfg", "limine/limine.cfg", "syslinux/syslinux.cfg", "extlinux/extlinux.conf")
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


def is_kernel(file):
    with open(file, "rb") as f:
        return f.read(0x206)[0x202:] == b"HdrS"


def kernel(at, top, root):
    """What starts a system on an old PC when it does not have GRUB. top is its folder /boot, root what its settings say when no menu does."""
    here = os.path.realpath(at)

    def real(path, folder=""):
        """The file that a menu means, seen from the top of the partition. Nothing if it is not there or leads out of it."""
        path = re.sub(r"^\w*(\([^)]*\):|:///)", "/", path.split("#")[0])  # boot():/file#check, boot:///file
        for start in ((folder,) if not path.startswith("/") else ("", top, top.removesuffix("boot/"))):
            file = os.path.realpath(f"{at}/{start}/{path}")
            if os.path.isfile(file) and re.fullmatch(re.escape(here) + r"/[A-Za-z0-9._/@+-]+", file):
                return file[len(here):]
        return None

    def values(entry, words):
        return re.findall(rf"^\s*(?:{words})\s*[:=\s]\s*(.*?)\s*$", entry, re.M | re.I)

    for menu in [top + m for m in MENUS] + [top.removesuffix("boot/") + "limine.conf"]:
        if not real("/" + menu) or real("/" + menu) != os.path.normpath("/" + menu):
            continue
        with open(f"{at}/{menu}", encoding="utf-8", errors="replace") as f:
            entries_there = re.split(r"^\s*(?:[/:]|label\s)", f.read(200000), flags=re.M | re.I)
        for entry in entries_there:
            file = next((real(k, os.path.dirname(menu)) for k in values(entry, "kernel_path|path|linux|kernel")), None)
            words = (values(entry, "cmdline|kernel_cmdline|append") or [""])[0].split()
            lists = values(entry, "module_path|initrd") + [w[7:] for w in words if w.startswith("initrd=")]  # Syslinux knows both ways
            settings = " ".join(w for w in words if not w.startswith("initrd="))
            more = [real(one, os.path.dirname(menu)) for line in lists for one in line.split(",")]
            if file and is_kernel(at + file) and settings and None not in more and re.fullmatch(r"[A-Za-z0-9 ._,:=/@+%-]+", settings):
                return {"kernel": file, "more": more, "settings": settings}
    if not root:
        return None
    # No menu that we understand. The newest kernel, and the start files with the same ending.
    for file in sorted(glob.glob(f"{glob.escape(at)}/{top}vmlinuz*"), key=os.path.getmtime, reverse=True):
        file, ending = real("/" + top + os.path.basename(file)), os.path.basename(file).partition("-")[2]
        more = [real(f"/{top}{name}") for name in (f"initramfs-{ending}.img", f"initrd.img-{ending}", f"initrd-{ending}")]
        if file and is_kernel(at + file) and any(more):
            early = [real(f"/{top}{name}") for name in ("intel-ucode.img", "amd-ucode.img")]
            return {"kernel": file, "more": [m for m in early if m] + [m for m in more if m][:1], "settings": root}
    return None


def look(parts, own, own_drives, modern, open_part=Open):
    """What is there: systems, start programs, menus, and whether something is locked."""
    systems, loaders, menus, kernels, locked, seen = [], [], [], [], False, set(own)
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
                    if system and not modern:
                        root = f"root=UUID={uuid} rw" + (f" rootflags=subvol=/{inside.rstrip('/')}" if inside and part["fstype"] == "btrfs" else "")
                        direct = kernel(at, inside + "boot/", root)
                        if direct:
                            kernels.append({**direct, "uuid": uuid, "inside": inside, "module": LINUX[part["fstype"]]})
                    # With a partition of its own for /boot, there is no "boot/" in front.
                    for folder in ("boot/grub", "boot/grub2", "grub", "grub2"):
                        place = {"uuid": uuid, "inside": inside, "path": f"/{inside}{folder}", "module": LINUX[part["fstype"]]}
                        if not modern and os.path.isfile(f"{at}{place['path']}/i386-pc/core.img"):
                            loaders.append({**place, "path": f"{place['path']}/i386-pc/core.img", "folder": ""})
                        elif modern and os.path.isfile(f"{at}{place['path']}/grub.cfg"):
                            menus.append(place)
        elif part["fstype"] in LOCKED:
            locked = True
        if not modern and part["fstype"] in (*LINUX, "vfat"):  # /boot can be a partition of its own
            with open_part(part) as at:
                direct = kernel(at, "", None) if at else None
                if direct:
                    kernels.append({**direct, "uuid": uuid, "inside": None, "module": LINUX.get(part["fstype"], "fat")})
    return systems, loaders, menus, kernels, locked


def entries(systems, loaders, menus, kernels, locked, modern):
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

    # On an old PC, whatever is left has no GRUB of its own.
    for direct in kernels:
        if direct["inside"] is not None:
            name = take(lambda s: (s["uuid"], s["inside"]) == (direct["uuid"], direct["inside"]))
        else:
            name = take(lambda s: s["uuid"].lower() in direct["settings"].lower()) or (take(lambda s: True) if len(left) == 1 or not locked else None)
            name = name or ("Another Linux" if locked and not left else None)
        if name:
            found.append((name, direct))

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
        elif start.get("kernel"):
            lines += [f"insmod {start['module']}", search, f"linux {start['kernel']} {start['settings']}"]
            lines += [f"initrd {' '.join(start['more'])}"] if start["more"] else []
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
