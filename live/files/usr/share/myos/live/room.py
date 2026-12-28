#!/usr/bin/python3 -I
"""Makes room on a drive that another system fills, without deleting anything. For the page "Room" of the first window.

room.py info                 what is on the drives in this PC, as JSON
room.py make PARTITION SIZE  as root: gives PARTITION this new size in bytes. What it loses is free for the installer.
                             Says how far it is, one JSON per line. The last one has "done" or "problem".

The installer itself cannot make btrfs smaller, and that is what Fedora, Arch and CachyOS use. For the others it shows a tiny button next to
one that deletes everything. The order is always: first the file system inside gets smaller, then the partition around it. So at every
moment the partition is at least as big as what is in it.
"""
import importlib.machinery, importlib.util, json, os, re, subprocess, sys, tempfile

GB, MIB = 1000 ** 3, 1024 ** 2
EFI = os.environ.get("EFI", "1" if os.path.isdir("/sys/firmware/efi") else "")
ESP, BIOS_BOOT = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b", "21686148-6449-6e6f-744e-656564454649"
NEED = 30 * GB  # less than this is too small for us, apps and updates
SPARE = 10 * GB  # what the other system keeps free at least
WORDS = {"env": {**os.environ, "LC_ALL": "C"}, "text": True, "errors": "replace"}
_loader = importlib.machinery.SourceFileLoader("other_linux", os.environ.get("OTHER_LINUX", "/usr/share/myos/other-linux.py"))
other = importlib.util.module_from_spec(importlib.util.spec_from_loader("other_linux", _loader))
_loader.exec_module(other)


class Problem(Exception):
    """A word for the page."""


def run(*command, give=None, limit=600):
    return subprocess.run(command, input=give, capture_output=True, timeout=limit, **WORDS)


def must(*command, problem="failed", **more):
    done = run(*command, **more)
    if done.returncode:
        print(command, done.stdout[-2000:], done.stderr[-2000:], file=sys.stderr)
        raise Problem(problem)
    return done.stdout


def say(**what):
    try:
        print(json.dumps(what), flush=True)
    except OSError:  # the window was closed. That must never stop this halfway
        pass


class Mounted:
    def __init__(self, part, options):
        self.part, self.options = part, options

    def __enter__(self):
        self.at = tempfile.mkdtemp(dir="/run")
        done = run("mount", "-t", "btrfs", "-o", f"subvolid=5,{self.options}", self.part, self.at)
        if done.returncode:
            os.rmdir(self.at)
            print(done.stderr, file=sys.stderr)
            raise Problem("broken")
        return self.at

    def __exit__(self, *_):
        subprocess.run(["umount", self.at], check=False)
        os.rmdir(self.at)


def asleep(at):
    """Did this Linux only fall asleep (hibernate) into a file? Then its files must not change, or they break when it wakes up."""
    for file in ("swapfile", "swap/swapfile", "@swap/swapfile", "@/swapfile", "@/swap/swapfile", "root/swapfile", "swap.img"):
        try:
            with open(f"{at}/{file}", "rb") as f:
                f.seek(4086)
                if f.read(9) in (b"S1SUSPEND", b"S2SUSPEND"):
                    return True
        except OSError:
            continue
    return False


# --- What each kind says about itself: used bytes, or a Problem
def used_btrfs(part):
    with Mounted(part, "ro,rescue=nologreplay") as at:
        if len(re.findall(r"^\s*devid ", must("btrfs", "filesystem", "show", "--raw", at), re.M)) != 1:
            raise Problem("several")
        if asleep(at):
            raise Problem("asleep")
        usage = must("btrfs", "filesystem", "usage", "--raw", at)
        return int(re.search(r"^\s*Used:\s+(\d+)", usage, re.M).group(1))


def used_ext(part):
    facts = must("dumpe2fs", "-h", part, problem="broken")
    fact = lambda name: int(re.search(rf"^{name}:\s+(\d+)", facts, re.M).group(1))
    return (fact("Block count") - fact("Free blocks")) * fact("Block size")


def windows_asleep(part):
    """"Shut down" in Windows only puts it to sleep, unless someone switched that off ("fast startup"). When it wakes up, it writes what it
    still knows of the drive from before. After making it smaller, that would break it. ntfsresize does not look for this."""
    with subprocess.Popen(["ntfscat", "--force", part, "hiberfil.sys"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as cat:
        start = cat.stdout.read(4)
        cat.kill()
    return start.lower() in (b"hibr", b"rstr")


def used_ntfs(part):  # without "--force", it also says when Windows did not close it properly
    done = run("ntfsresize", "--info", "--no-progress-bar", part)
    said = done.stdout + done.stderr
    if re.search(r"scheduled for check|inconsistent|unclean|dirty", said, re.I):
        raise Problem("windows-asleep")
    found = re.search(r"You might resize at (\d+) bytes", said)
    if not found:
        print(said, file=sys.stderr)
        raise Problem("full" if "is full" in said else "broken")
    return int(found.group(1))


# These cannot get smaller at all, or not from here. The person should know before the installer offers to delete them.
FIXED = {"xfs": None, "f2fs": None, "ext2": None, "lvm2_member": "Linux", "linux_raid_member": "Linux", "bitlocker": "Windows", "crypto_luks": ""}
USED = {"btrfs": used_btrfs, "ext4": used_ext, "ext3": used_ext, "ntfs": used_ntfs}


def name_of(part, kind):
    """The system in there, or nothing when there are only files."""
    if FIXED.get(kind.lower()) is not None:
        return FIXED[kind.lower()]
    if kind == "ntfs":
        return "Windows" if "windows" in run("ntfsls", "--force", part).stdout.lower().split("\n") else None
    if kind in other.LINUX:
        with other.Open({"path": part, "fstype": kind}) as at:
            found = [system for system in (other.about(at, inside) for inside in other.INSIDE) if system] if at else []
            return found[0]["name"] if found else None
    return None


def free_room(disk):
    """The biggest free piece on this drive."""
    said = run("sfdisk", "--list-free", "--bytes", "--quiet", disk).stdout
    return max((int(size) for size in re.findall(r"^\s*\d+\s+\d+\s+\d+\s+(\d+)\s*$", said, re.M)), default=0)  # start, end, sectors, size


def can_be_pulled_out(disk):
    if disk["rm"]:
        return True
    try:  # small laptops have their drive soldered in, but as far as Linux knows, it is like a memory card
        with open(f"/sys/block/{os.path.basename(disk['path'])}/device/type") as f:
            if f.read().strip() == "MMC":
                return False
    except OSError:
        pass
    return disk["hotplug"]


def number_of(part):
    return int(re.search(r"(\d+)$", part["path"]).group(1))


def is_a(part, *types):
    return (part["parttype"] or "").lower() in types


def no_slot(disk, part):
    """Old PCs have drives with at most four parts. One of them can be a box with more inside ("extended"). The installer needs two for us:
    new ones, or one box for both."""
    if disk["pttype"] != "dos" or number_of(part) > 4:  # more than 4: this one is in the box already, and so is the room it gives away
        return False
    first = [p for p in disk["children"] if number_of(p) <= 4]
    return len(first) > (2 if any(is_a(p, "0x5", "0xf", "0x85") for p in first) else 3)


def other_way(disks, found, efi):
    """PCs start in the new way (UEFI) or in the old one (BIOS), and most sticks can be started in both. Installed in another way than the
    system next to us, neither start menu could offer the other system. Says which way that one uses, or nothing when it is the same."""
    parts = {disk["path"]: disk.get("children", []) for disk in disks}
    esp = {path for path, inside in parts.items() if any(is_a(p, ESP, "0xef") for p in inside)}
    old = {path for path, inside in parts.items() if any(is_a(p, BIOS_BOOT) for p in inside)}
    kinds = {disk["path"]: disk["pttype"] for disk in disks}
    if efi and not esp and any(one["name"] and kinds[one["disk"]] == "dos" for one in found):
        return "bios"
    # Only when it is sure: some Linux systems have the part for UEFI and start in the old way.
    if not efi and any(one["name"] == "Windows" and kinds[one["disk"]] == "gpt" and one["disk"] in esp - old for one in found):
        return "uefi"
    return ""


def info():
    found = []
    # Only with NAME in it, the partitions are listed inside their drive.
    keys = "NAME,PATH,TYPE,RM,RO,HOTPLUG,SIZE,MODEL,PTTYPE,PARTTYPE,FSTYPE,MOUNTPOINTS"
    disks = json.loads(run("lsblk", "-J", "-b", "-o", keys).stdout or "{}").get("blockdevices", [])
    # A system that sleeps still remembers all its drives. In a locked Windows, nobody can see whether it does.
    kinds = {p["path"]: p["fstype"] or "" for disk in disks for p in disk.get("children", [])}
    windows = "asleep" if any(windows_asleep(path) for path, kind in kinds.items() if kind == "ntfs") else \
        "locked" if any(kind.lower() == "bitlocker" for kind in kinds.values()) else ""
    sleeping = "swsuspend" in kinds.values()
    for disk in disks:
        parts = [p for p in disk.get("children", []) if p["type"] == "part"]
        if disk["type"] not in ("disk", "loop") or disk["ro"] or can_be_pulled_out(disk) or not disk["pttype"] or not parts:
            continue
        room = free_room(disk["path"])
        for part in parts:
            kind = part["fstype"] or ""
            if (kind not in USED and kind.lower() not in FIXED) or part["size"] < NEED:
                continue
            one = {"disk": disk["path"], "drive": other.clean(disk["model"] or ""), "part": part["path"], "size": part["size"], "room": room, "kind": kind}
            if kind == "ntfs" and windows == "locked":
                continue
            one["name"] = "" if any(part["mountpoints"]) else name_of(part["path"], kind) or ""
            try:
                if kind not in USED:
                    raise Problem({"bitlocker": "bitlocker", "crypto_luks": "locked"}.get(kind.lower(), "fixed"))
                if any(part["mountpoints"]):
                    raise Problem("open")
                if kind == "ntfs" and windows == "asleep":
                    raise Problem("windows-asleep")
                if sleeping:
                    raise Problem("asleep")
                if no_slot(disk, part):
                    raise Problem("four")
                one["used"] = USED[kind](part["path"])
                one["most"] = (part["size"] - one["used"] - max(SPARE, one["used"] // 10)) // MIB * MIB  # what it can give away
                if one["most"] < NEED:
                    raise Problem("full")
            except Problem as problem:
                one["problem"] = str(problem)
            if one["name"] or "most" in one or one["problem"] in ("locked", "open"):
                found.append(one)
    # First what can give the most.
    found.sort(key=lambda one: ("problem" in one, -one.get("most", 0)))
    # Is there a reason to ask? Something is on a drive, and next to it is no room.
    start = other_way(disks, found, EFI)
    return {"need": NEED, "ask": bool(start) or any(one["room"] < NEED for one in found), "start": start, "parts": [one for one in found if one["room"] < NEED]}


# --- Making it smaller. Each one makes the file system fit into "size" bytes, and leaves everything as it was when it cannot.
def shrink_btrfs(part, size):
    with Mounted(part, "rw") as at:
        if asleep(at):
            raise Problem("asleep")
        shown = must("btrfs", "filesystem", "show", "--raw", at)
        (number, now), = re.findall(r"^\s*devid\s+(\d+) size (\d+)", shown, re.M)
        now, goal = int(now), size - MIB
        # Half-empty pieces first: they are quick to put together, and then there is less to move.
        run("btrfs", "balance", "start", "-dusage=25", at, limit=None)
        # In small steps. After each one, the file system is complete, whatever happens. And the person sees that it goes on.
        step = max(GB, (now - goal) // 40)
        try:
            for to in [*range(now - step, goal, -step), goal]:
                must("btrfs", "filesystem", "resize", f"{number}:{to // 65536 * 65536}", at, problem="full", limit=None)
                say(progress=round((now - to) / (now - goal), 3))
        except Problem:
            run("btrfs", "filesystem", "resize", f"{number}:max", at)
            raise


def shrink_ext(part, size):
    if run("e2fsck", "-f", "-p", part, limit=None).returncode > 1:
        raise Problem("broken")
    # It cannot stop halfway: resize2fs looks first whether all fits.
    must("resize2fs", part, f"{(size - MIB) // 1024}K", problem="full", limit=None)


def shrink_ntfs(part, size):
    size = (size - MIB) // MIB * MIB
    # The same without doing anything, first.
    must("ntfsresize", "--force", "--no-progress-bar", "--no-action", "--size", str(size), part, problem="full", limit=None)
    must("ntfsresize", "--force", "--force", "--no-progress-bar", "--size", str(size), part, give="y\n", problem="failed", limit=None)


SHRINK = {"btrfs": shrink_btrfs, "ext4": shrink_ext, "ext3": shrink_ext, "ntfs": shrink_ntfs}


def make(path, size):
    part = next((one for one in info()["parts"] if one["part"] == path), None)
    size = size // MIB * MIB
    if not part or "problem" in part:
        raise Problem(part["problem"] if part else "failed")
    if not part["size"] - part["most"] <= size < part["size"]:
        raise Problem("full")
    say(progress=0)
    SHRINK[part["kind"]](path, size)
    number = str(number_of({"path": path}))
    sector = int(must("blockdev", "--getss", part["disk"]))
    # Only the size of this one line changes. Its start, its type and its name stay.
    must("sfdisk", "--no-reread", "--no-tell-kernel", "-N", number, part["disk"], give=f", {size // sector}\n")
    must("partx", "--update", "--nr", number, part["disk"])
    run("udevadm", "settle", "--timeout=20")
    if part["kind"] == "btrfs":  # what was left over for the round numbers
        with Mounted(path, "rw") as at:
            run("btrfs", "filesystem", "resize", "max", at)
    now = int(must("blockdev", "--getsize64", path))
    if now != size:
        print(f"{path} has {now} bytes, wanted {size}", file=sys.stderr)
        raise Problem("restart")
    say(done=True, room=max(free_room(part["disk"]), part["size"] - size))


def main():
    if sys.argv[1:] == ["info"]:
        print(json.dumps(info()))
    elif len(sys.argv) == 4 and sys.argv[1] == "make" and re.fullmatch(r"/dev/[A-Za-z0-9]+", sys.argv[2]) and sys.argv[3].isdigit():
        try:
            make(sys.argv[2], int(sys.argv[3]))
        except Problem as problem:
            say(problem=str(problem))
            return 1
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
