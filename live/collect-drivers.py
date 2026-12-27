#!/usr/bin/python3
# While building the ISO: collects what an NVIDIA version has and the normal one does not, so the ISO can switch
# to it at start. Usage: collect-drivers.py FOLDER_OF_THE_NVIDIA_VERSION TARGET
import filecmp, os, shutil, stat, sys

source, target = sys.argv[1:3]
skip = ("usr/lib/sysimage", "usr/share/rpm", "usr/share/doc", "usr/share/man", "usr/share/licenses", "usr/lib/.build-id",
        "usr/lib/bootc", "usr/lib/ostree", "usr/lib/ostree-boot", "usr/lib/dracut", "usr/lib/os-release", "usr/lib/efi",
        "usr/lib/systemd/system-preset")
etc = ("etc/nvidia", "etc/OpenCL", "etc/ld.so.conf.d", "etc/vulkan")
new, changed, size = 0, [], 0
for top in ("usr", *etc):
    for folder, folders, files in os.walk(os.path.join(source, top)):
        here = os.path.relpath(folder, source)
        folders[:] = [f for f in folders if f"{here}/{f}" not in skip and f != "__pycache__"]
        for name in files + [f for f in folders if os.path.islink(os.path.join(folder, f))]:
            path = f"{here}/{name}"
            if path in skip or name == "initramfs.img": continue
            theirs, ours = os.path.join(source, path), "/" + path
            info = os.lstat(theirs)
            if os.path.lexists(ours):
                mine = os.lstat(ours)
                if stat.S_IFMT(mine.st_mode) == stat.S_IFMT(info.st_mode):
                    if stat.S_ISLNK(info.st_mode) and os.readlink(theirs) == os.readlink(ours): continue
                    if stat.S_ISREG(info.st_mode) and info.st_size == mine.st_size and filecmp.cmp(theirs, ours, False): continue
                changed.append(path)
            if not (stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode)): continue
            place = os.path.join(target, path)
            os.makedirs(os.path.dirname(place), exist_ok=True)
            shutil.copy2(theirs, place, follow_symlinks=False)
            new += 1; size += info.st_size if stat.S_ISREG(info.st_mode) else 0
print(f"{target}: {new} files, {size // 1000000} MB. Different from the normal version, not new: {len(changed)}")
print("\n".join("  " + path for path in sorted(changed)))
# The driver never changes files of our own. If one differs, these two versions are not of the same age.
ours = [path for path in changed if "myos" in path and path != "usr/share/myos/graphics-version"]
if ours: sys.exit("Not made from this normal version, because these are different: " + " ".join(sorted(ours)))
