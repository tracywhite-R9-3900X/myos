#!/usr/bin/env python3
"""The traps on old PCs that room.py on the stick knows, with made-up drives: the answer is about the list of parts only."""
import importlib.machinery, importlib.util, os, sys

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
os.environ.setdefault("OTHER_LINUX", f"{root}/system_files/usr/share/myos/other-linux.py")
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("room", f"{root}/live/files/usr/share/myos/live/room.py")
room = importlib.util.module_from_spec(importlib.util.spec_from_loader("room", loader))
loader.exec_module(room)


def disk(table, *types):
    return {"path": "/dev/sda", "pttype": table, "children": [{"path": f"/dev/sda{n}", "parttype": t} for n, t in types]}


def fits(which, *types):
    """Would the installer find a place for our parts, when this one gets smaller?"""
    drive = disk("dos", *types)
    return not room.no_slot(drive, next(p for p in drive["children"] if p["path"] == f"/dev/sda{which}"))


def way(drive, name, efi):
    return room.other_way([drive], [{"name": name, "disk": "/dev/sda"}], efi)


PART, BOX, EMPTY = "0x7", "0xf", "0fc63daf-8483-4772-8e79-3d69d8477de4"
modern, old = disk("gpt", (1, room.ESP), (3, EMPTY)), disk("dos", (1, PART))
checks = [
    ("one part", fits(1, (1, PART)), True),
    ("three parts", fits(2, (1, PART), (2, PART), (3, PART)), True),
    ("four parts", fits(2, (1, PART), (2, PART), (3, PART), (4, PART)), False),
    ("two and a box", fits(1, (1, PART), (2, PART), (3, BOX), (5, PART)), False),
    ("one and a box", fits(1, (1, PART), (2, BOX), (5, PART)), True),
    ("inside the box", fits(5, (1, PART), (2, PART), (3, PART), (4, BOX), (5, PART)), True),
    ("modern Windows, stick started the old way", way(modern, "Windows", ""), "uefi"),
    ("modern Windows, stick started the new way", way(modern, "Windows", "1"), ""),
    ("old Windows, stick started the new way", way(old, "Windows", "1"), "bios"),
    ("old Windows, stick started the old way", way(old, "Windows", ""), ""),
    ("Linux that may start in both ways", way(disk("gpt", (1, room.ESP), (2, room.BIOS_BOOT), (3, EMPTY)), "Ubuntu", ""), ""),
    ("only files", way(old, "", "1"), ""),
]
wrong = [f"{name}: {got!r} instead of {right!r}" for name, got, right in checks if got != right]
print("\n".join(wrong) or f"{len(checks)} rules are right")
sys.exit(bool(wrong))
