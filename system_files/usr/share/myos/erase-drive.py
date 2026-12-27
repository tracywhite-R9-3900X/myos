#!/usr/bin/python3
"""Empty a USB stick, USB drive or memory card and set it up again. For the window "Erase a USB drive".

erase-drive.py list                         which ones there are, as JSON
erase-drive.py what DEVICE                  what is on it, so nobody erases the wrong one
erase-drive.py erase DEVICE SEQ KIND NAME   erase it. SEQ is from "list" and changes with every plugging in.
                                            KIND: any (exFAT) or old (FAT32, which old TVs and cars can read)
erase-drive.py open DEVICE                  show it in the file manager

udisks does the work and has its own rules: it lets people erase outside drives, and nothing inside the PC.
"""
import json
import os
import re
import subprocess
import sys
import unicodedata

OUTSIDE = ("/run/media/", "/media/", "/mnt/", "/var/mnt/")
HIDDEN = {"system volume information", "$recycle.bin", "lost+found", "found.000", "recycler"}
SAID = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "myos-sticks")  # these get no "is plugged in" (libexec/myos/stick)


def run(*command, limit=60):
    return subprocess.run(command, capture_output=True, text=True, timeout=limit, check=False)


def parts(device):
    """Everything on a drive, the deepest first."""
    for part in device.get("children") or []:
        yield from parts(part)
        yield part


def mounts(device):
    return [m for m in device.get("mountpoints") or [] if m]


def drives():
    fields = "PATH,NAME,TYPE,SIZE,RM,RO,TRAN,VENDOR,MODEL,FSTYPE,LABEL,MOUNTPOINTS"
    listed = json.loads(subprocess.run(["lsblk", "--json", "--bytes", "-o", fields], capture_output=True, check=True, timeout=30).stdout)
    found = []
    for device in listed["blockdevices"]:
        card = device["name"].startswith("mmcblk")
        if device["type"] != "disk" or not device["size"] or not (device["tran"] == "usb" or device["rm"] or card):
            continue
        inside = list(parts(device)) or [device]
        # The system itself can be on an outside drive, or on the stick it was started from.
        if any(not m.startswith(OUTSIDE) for d in [device, *inside] for m in mounts(d)):
            continue
        # A memory chip that is soldered in looks like a card.
        if card and read(f"/sys/block/{device['name']}/device/type") != "SD":
            continue
        model = " ".join(f"{device.get('vendor') or ''} {(device.get('model') or '').replace('_', ' ')}".split())
        found.append({
            "device": device["path"], "seq": read(f"/sys/block/{device['name']}/diskseq"), "size": device["size"], "card": card,
            "names": [d["label"] for d in inside if d.get("label")], "model": model, "closed": bool(device["ro"]), "inside": inside})
    return found


def read(file):
    try:
        with open(file, encoding="utf-8") as opened:
            return opened.read().strip()
    except OSError:
        return ""


def what(device):
    drive = next((d for d in drives() if d["device"] == device), None)
    if not drive:
        return {"error": "gone"}
    names, used, locked, unknown = [], 0, False, False
    for part in drive["inside"]:
        kind = part.get("fstype") or ""
        if kind in ("BitLocker", "crypto_LUKS"):
            locked = locked or not part.get("children")
            continue
        place = mounts(part)[0] if mounts(part) else ""
        ours = False
        if not place and kind and kind != "swap":
            done = run("udisksctl", "mount", "--no-user-interaction", "--options", "ro", "--block-device", part["path"])
            match = re.search(r" at (/.+?)\.?\s*$", done.stdout)
            place, ours = (match.group(1), True) if match else ("", False)
        if not place:
            unknown = unknown or bool(kind)
            continue
        try:
            names += sorted((n for n in os.listdir(place) if not n.startswith(".") and n.lower() not in HIDDEN), key=str.lower)
            state = os.statvfs(place)
            used += (state.f_blocks - state.f_bfree) * state.f_frsize
        except OSError:
            unknown = True
        if ours:
            run("udisksctl", "unmount", "--no-user-interaction", "--block-device", part["path"])
    return {"names": [n.encode("utf-8", "replace").decode() for n in names[:6]], "more": max(0, len(names) - 6), "used": used, "locked": locked, "unknown": unknown}


def call(path, interface, method, signature, *values):
    """Ask udisks for something. Returns its answer, or raises the reason."""
    done = run("busctl", "--system", "--json=short", "--timeout=900", "call", "org.freedesktop.UDisks2", path, "org.freedesktop.UDisks2." + interface, method, signature, *values, limit=930)
    if done.returncode:
        print(done.stderr.strip(), file=sys.stderr)
        raise RuntimeError(reason(done.stderr))
    return json.loads(done.stdout)["data"] if done.stdout.strip() else []


def reason(text):
    text = text.lower()
    return "refused" if "notauthorized" in text or "not authorized" in text else "busy" if "busy" in text else "failed"


def erase(device, seq, kind, name=""):
    drive = next((d for d in drives() if d["device"] == device and d["seq"] == seq), None)
    if not drive:
        return {"end": "gone"}
    if drive["closed"]:
        return {"end": "closed"}
    if kind == "old":  # knows no small letters and no accents
        name = re.sub(r"[^A-Z0-9 _-]", "", unicodedata.normalize("NFKD", name).upper())
    name = "".join(c for c in name if c.isalnum() or c in " -_").strip()[:11]
    with open(SAID, "a", encoding="utf-8") as said:
        said.write(f"{seq}\n")
    try:
        for part in drive["inside"]:
            # Closing it writes what is still on its way, which can take a while on a slow stick.
            for _ in mounts(part):
                done = run("udisksctl", "unmount", "--block-device", part["path"], limit=900)
                if done.returncode:
                    print(done.stderr.strip(), file=sys.stderr)
                    return {"end": reason(done.stderr)}
            if part.get("fstype") in ("BitLocker", "crypto_LUKS") and part.get("children"):
                run("udisksctl", "lock", "--block-device", part["path"])
        path = "/org/freedesktop/UDisks2/block_devices/" + os.path.basename(device)
        big = drive["size"] > 2 * 10**12  # more than the old kind of list can hold
        call(path, "Block", "Format", "sa{sv}", "gpt" if big else "dos", "0")
        what_for = "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7" if big else "0x0c" if kind == "old" else "0x07"
        answer = call(path, "PartitionTable", "CreatePartitionAndFormat", "ttssa{sv}sa{sv}", "1048576", "0", what_for, "", "0",
                      "vfat" if kind == "old" else "exfat", *(["1", "label", "s", name] if name else ["0"]))
        return {"end": "done", "device": "/dev/" + os.path.basename(answer[0]), "name": name}
    except RuntimeError as why:
        return {"end": str(why)}
    finally:
        run("udevadm", "settle", "--timeout=5")


def show(device):
    run("gio", "mount", "-d", device)
    place = run("findmnt", "-no", "TARGET", device).stdout.split("\n")[0]
    # Started by the desktop, so it stays open when this window closes.
    return {"opened": bool(place) and run("niri", "msg", "action", "spawn", "--", "gio", "open", place).returncode == 0}


if __name__ == "__main__":
    does = {"list": lambda: {"drives": [{k: v for k, v in d.items() if k != "inside"} for d in drives()]}, "what": what, "erase": erase, "open": show}
    print(json.dumps(does[sys.argv[1]](*sys.argv[2:])))
