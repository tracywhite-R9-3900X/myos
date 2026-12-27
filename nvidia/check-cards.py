#!/usr/bin/python3
# Compares the rule in which-graphics with the driver's own list of cards. If NVIDIA drops older cards from a new
# driver, this stops the build, instead of giving those people a black screen. Usage: check-cards.py nvidia|nvidia-lts
import re, sys

kind = sys.argv[1]
listed = {int(number, 16) for number in re.findall(
    r"v000010DEd0000([0-9A-Fa-f]{4})", open("/usr/share/metainfo/com.nvidia.driver.metainfo.xml").read())}
low, high = {"nvidia": (0x1E00, 0xFFFF), "nvidia-lts": (0x1340, 0x1DFF)}[kind]
# One card of every generation that this version promises to support, oldest first.
promised = {
    "nvidia": {0x1E04: "RTX 2080 Ti", 0x1F82: "GTX 1650", 0x2184: "GTX 1660", 0x1FB1: "Quadro T1000", 0x1E30: "Quadro RTX 6000",
               0x2204: "RTX 3090", 0x2684: "RTX 4090", 0x2B85: "RTX 5090"},
    "nvidia-lts": {0x1380: "GTX 750 Ti", 0x13C2: "GTX 970", 0x1B06: "GTX 1080 Ti", 0x1D01: "GT 1030", 0x1C30: "Quadro P2000",
                   0x13BA: "Quadro K2200", 0x1D81: "TITAN V"},
}[kind]
ours = {number for number in listed if low <= number <= high}
print(f"The driver lists {len(listed)} cards. {len(ours)} of them get this version.")
problems = [f"{name} ({number:04X}) is no longer in this driver" for number, name in promised.items() if number not in listed]
if kind == "nvidia":
    problems += [f"card {number:04X} is in the newest driver, but the rule sends it elsewhere" for number in listed - ours]
if problems:
    sys.exit("which-graphics no longer fits this driver:\n  " + "\n  ".join(problems))
print("The rule fits.")
