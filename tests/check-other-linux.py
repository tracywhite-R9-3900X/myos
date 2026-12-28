#!/usr/bin/env python3
"""What the start menu gets for other Linux systems, with pretend drives made of folders."""
import importlib.machinery, importlib.util, pathlib, sys, tempfile

sys.dont_write_bytecode = True
file = str(pathlib.Path(__file__).parent.parent / "system_files/usr/share/myos/other-linux.py")
loader = importlib.machinery.SourceFileLoader("other_linux", file)
other = importlib.util.module_from_spec(importlib.util.spec_from_loader("other_linux", loader))
loader.exec_module(other)
failures = 0


class Folder:
    def __init__(self, part):
        self.at = part["at"]

    def __enter__(self):
        return self.at

    def __exit__(self, *_):
        pass


def pc(*parts):
    """(kind, uuid, drive, {file: text}), ..."""
    made = []
    for kind, uuid, drive, files in parts:
        at = tempfile.mkdtemp(prefix="other-linux-")
        for name, text in files.items():
            path = pathlib.Path(at, name)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.symlink_to(text[2:]) if text.startswith("->") else path.write_text(text)
        made.append({"path": f"/dev/{drive}x", "rm": drive == "usb", "fstype": "vfat" if kind == "efi" else kind, "uuid": uuid,
                     "parttype": other.EFI if kind == "efi" else "", "pkname": drive, "at": at})
    return made


def check(name, want, modern, *parts):
    """want: for each entry its name, and a word that must be in its lines."""
    global failures
    got = other.entries(*other.look(pc(*parts), {"0a"}, {"sda"}, modern, Folder), modern)
    fine = [n for n, _ in got] == [n for n, _ in want] and all(word in "\n".join(lines) for (_, word), (_, lines) in zip(want, got))
    print("ok  " if fine else "FAIL", name)
    if not fine:
        failures += 1
        print("     wanted", want, "\n     got   ", got)


ARCH = 'NAME="Arch Linux"\nPRETTY_NAME="Arch Linux"\nID=arch\n'
CACHY = 'NAME="CachyOS Linux"\nPRETTY_NAME="CachyOS"\nID=cachyos\n'
UBUNTU = 'PRETTY_NAME="Ubuntu 26.04 LTS"\nID=ubuntu\n'
FEDORA = 'PRETTY_NAME="Fedora Linux 44 (Workstation Edition)"\nID=fedora\n'
CORE = "boot/grub/i386-pc/core.img"
OURS = ("btrfs", "0a", "sda", {"etc/os-release": "PRETTY_NAME=Nocturne\nID=fedora\n", CORE: "x", "boot/grub2/grub.cfg": "x"})

check("alone on the PC", [], True, OURS, ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x", "EFI/BOOT/BOOTX64.EFI": "x"}))
check("alone on an old PC", [], False, OURS)
check("only Windows next to us: that has its own entry", [], True, OURS, ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x", "EFI/Microsoft/Boot/bootmgfw.efi": "x"}))
check("old PC, Arch in @", [("Arch Linux", "multiboot /@/boot/grub/i386-pc/core.img")], False, OURS, ("btrfs", "b1", "sda", {"@/usr/lib/os-release": ARCH, "@/" + CORE: "x"}))
check("old PC, partition of its own for /boot", [("Ubuntu 26.04 LTS", "multiboot /grub/i386-pc/core.img")], False, OURS,
      ("ext4", "b1", "sda", {"grub/i386-pc/core.img": "x"}), ("ext4", "b2", "sda", {"etc/os-release": UBUNTU}))
check("old PC, two others", [("Arch Linux", "b1"), ("Ubuntu 26.04 LTS", "b2")], False, OURS,
      ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH, "@/" + CORE: "x"}), ("ext4", "b2", "sdb", {"etc/os-release": UBUNTU, CORE: "x"}))
check("Arch, folder with its name", [("Arch Linux", 'chainloader "/EFI/arch/grubx64.efi"')], True, OURS,
      ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x", "EFI/arch/grubx64.efi": "x"}), ("btrfs", "b1", "sda", {"@/usr/lib/os-release": ARCH, "@/boot/grub/grub.cfg": "x"}))
check("Arch, folder GRUB", [("Arch Linux", "/EFI/GRUB/grubx64.efi")], True, OURS, ("efi", "E1", "sda", {"EFI/GRUB/grubx64.efi": "x"}), ("ext4", "b1", "sda", {"etc/os-release": ARCH}))
check("CachyOS with Limine, on another drive", [("CachyOS", "/EFI/limine/limine_x64.efi")], True, OURS,
      ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x"}), ("efi", "E2", "sdb", {"EFI/limine/limine_x64.efi": "x", "EFI/BOOT/BOOTX64.EFI": "x"}), ("btrfs", "b1", "sdb", {"@/etc/os-release": CACHY}))
check("systemd-boot", [("CachyOS", "systemd-bootx64.efi")], True, OURS, ("efi", "E1", "sda", {"EFI/systemd/systemd-bootx64.efi": "x"}), ("btrfs", "b1", "sda", {"@/etc/os-release": CACHY}))
check("ours took its place: its own menu", [("Arch Linux", "configfile /@/boot/grub/grub.cfg")], True, OURS,
      ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x", "EFI/BOOT/BOOTX64.EFI": "x"}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH, "@/boot/grub/grub.cfg": "x"}))
check("Fedora on the same drive, /boot of its own", [("Fedora Linux 44 (Workstation Edition)", "configfile /grub2/grub.cfg")], True, OURS,
      ("efi", "E1", "sda", {"EFI/fedora/shimx64.efi": "x"}), ("ext4", "b1", "sda", {"grub2/grub.cfg": "x"}), ("btrfs", "b2", "sda", {"root/etc/os-release": FEDORA}))
check("Fedora on another drive", [("Fedora Linux 44 (Workstation Edition)", 'chainloader "/EFI/fedora/shimx64.efi"')], True, OURS,
      ("efi", "E2", "sdb", {"EFI/fedora/shimx64.efi": "x", "EFI/fedora/grubx64.efi": "x"}), ("btrfs", "b2", "sdb", {"root/etc/os-release": FEDORA}))
check("a leftover start program without its system", [], True, OURS, ("efi", "E1", "sda", {"EFI/ubuntu/shimx64.efi": "x"}))
check("a leftover next to a real one", [("Arch Linux", "/EFI/arch/")], True, OURS,
      ("efi", "E1", "sda", {"EFI/ubuntu/shimx64.efi": "x", "EFI/arch/grubx64.efi": "x"}), ("ext4", "b1", "sda", {"etc/os-release": ARCH}))
check("a locked system", [("Another Linux", "/EFI/arch/")], True, OURS, ("efi", "E1", "sda", {"EFI/arch/grubx64.efi": "x"}), ("crypto_LUKS", "c1", "sda", {}))
check("files of the PC's maker", [], True, OURS, ("efi", "E1", "sda", {"EFI/Dell/tools.efi": "x"}), ("crypto_LUKS", "c1", "sda", {}))
check("a drive with only files", [], True, OURS, ("ext4", "f1", "sdb", {"cat.jpg": "x"}))
check("a USB stick with a system", [], False, OURS, ("ext4", "b1", "usb", {"etc/os-release": ARCH, CORE: "x"}))
check("two with the same name", [("Arch Linux", "b1"), ("Arch Linux (2)", "b2")], False, OURS,
      ("ext4", "b1", "sda", {"etc/os-release": ARCH, CORE: "x"}), ("ext4", "b2", "sdb", {"etc/os-release": ARCH, CORE: "x"}))
check("a name that wants to be a command", [("Evil insmod x linux evil", "multiboot")], False, OURS,
      ("ext4", "b1", "sda", {"etc/os-release": 'PRETTY_NAME="Evil\\"; insmod x; {linux $evil}"\n', CORE: "x"}))
check("a link that leads into our own system", [], False, OURS, ("ext4", "b1", "sda", {"etc/os-release": "->/etc/os-release", "cat.jpg": "x"}))
check("a folder with a strange name", [], True, OURS, ("efi", "E1", "sda", {'EFI/a"; reboot/grubx64.efi': "x"}), ("ext4", "b1", "sda", {"etc/os-release": ARCH}))
KERNEL = "\0" * 0x202 + "HdrS"
LIMINE = "timeout: 5\n\n/Arch Linux\n    protocol: linux\n    path: boot():/vmlinuz-linux\n    cmdline: root=UUID=b1 rw rootflags=subvol=/@\n    module_path: boot():/initramfs-linux.img\n"
KERNELS = {"vmlinuz-linux": KERNEL, "initramfs-linux.img": "x"}
SYSLINUX = "DEFAULT arch\nLABEL arch\n    MENU LABEL Arch Linux\n    LINUX ../vmlinuz-linux\n    APPEND root=/dev/sda3 rw\n    INITRD ../intel-ucode.img,../initramfs-linux.img\nLABEL hdt\n    COM32 hdt.c32\n"
check("old PC, Limine, /boot of its own", [("Arch Linux", "linux /vmlinuz-linux root=UUID=b1 rw rootflags=subvol=/@\ninitrd /initramfs-linux.img")], False, OURS,
      ("vfat", "F1", "sda", {"limine.conf": LIMINE, **KERNELS}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
check("old PC, Limine as CachyOS sets it up", [("CachyOS", "linux /4f/linux-cachyos/vmlinuz-linux-cachyos quiet root=UUID=b1\ninitrd /4f/linux-cachyos/initramfs")], False, OURS,
      ("vfat", "F1", "sda", {"limine.conf": "/+CachyOS\n  //linux-cachyos\n  protocol: linux\n  module_path: boot():/4f/linux-cachyos/initramfs#ab12\n  path: boot():/4f/linux-cachyos/vmlinuz-linux-cachyos#cd34\n  cmdline: quiet root=UUID=b1\n",
                             "4f/linux-cachyos/initramfs": "x", "4f/linux-cachyos/vmlinuz-linux-cachyos": KERNEL}), ("btrfs", "b1", "sda", {"@/etc/os-release": CACHY}))
check("old PC, an older Limine", [("Arch Linux", "linux /vmlinuz-linux root=/dev/sda2 rw\ninitrd /initramfs-linux.img")], False, OURS,
      ("ext4", "F1", "sda", {"limine/limine.cfg": "TIMEOUT=5\n:Arch Linux\nPROTOCOL=linux\nKERNEL_PATH=boot:///vmlinuz-linux\nCMDLINE=root=/dev/sda2 rw\nMODULE_PATH=boot:///initramfs-linux.img\n", **KERNELS}),
      ("ext4", "b1", "sda", {"etc/os-release": ARCH}))
check("old PC, Syslinux in the system", [("Arch Linux", "linux /boot/vmlinuz-linux root=/dev/sda3 rw\ninitrd /boot/intel-ucode.img /boot/initramfs-linux.img")], False, OURS,
      ("ext4", "b1", "sda", {"etc/os-release": ARCH, "boot/syslinux/syslinux.cfg": SYSLINUX, "boot/intel-ucode.img": "x", **{f"boot/{k}": v for k, v in KERNELS.items()}}))
check("old PC, Syslinux with everything in one line", [("Arch Linux", "linux /vmlinuz-linux root=/dev/sda3 rw\ninitrd /initramfs-linux.img")], False, OURS,
      ("ext4", "F1", "sda", {"syslinux/syslinux.cfg": "LABEL arch\n    KERNEL ../vmlinuz-linux\n    APPEND initrd=../initramfs-linux.img root=/dev/sda3 rw\n", **KERNELS}), ("ext4", "b1", "sda", {"etc/os-release": ARCH}))
check("old PC, no menu that we know", [("Arch Linux", "linux /@/boot/vmlinuz-linux root=UUID=b1 rw rootflags=subvol=/@\ninitrd /@/boot/amd-ucode.img /@/boot/initramfs-linux.img")], False, OURS,
      ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH, "@/boot/amd-ucode.img": "x", **{f"@/boot/{k}": v for k, v in KERNELS.items()}}))
check("old PC, GRUB goes first", [("Arch Linux", "multiboot")], False, OURS, ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH, "@/" + CORE: "x", **{f"@/boot/{k}": v for k, v in KERNELS.items()}}))
check("old PC, a locked system with Limine", [("Another Linux", "root=/dev/mapper/root")], False, OURS,
      ("vfat", "F1", "sda", {"limine.conf": LIMINE.replace("root=UUID=b1", "cryptdevice=UUID=c1:root root=/dev/mapper/root"), **KERNELS}), ("crypto_LUKS", "c1", "sda", {}))
check("old PC, a menu that wants to be a command", [], False, OURS,
      ("vfat", "F1", "sda", {"limine.conf": LIMINE.replace("rw", "rw; reboot"), **KERNELS}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
check("old PC, a menu that leads into our own system", [], False, OURS,
      ("ext4", "F1", "sda", {"limine.conf": LIMINE.replace("/vmlinuz-linux", "/../../../../../../etc/hostname"), **KERNELS}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
check("old PC, a file that is no kernel", [], False, OURS, ("vfat", "F1", "sda", {"limine.conf": LIMINE, **KERNELS, "vmlinuz-linux": "x"}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
check("old PC, a USB stick with only files", [], False, OURS, ("vfat", "F1", "usb", {"limine.conf": LIMINE, **KERNELS}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
check("modern PC: kernels are never started directly", [], True, OURS, ("vfat", "F1", "sda", {"limine.conf": LIMINE, **KERNELS}), ("btrfs", "b1", "sda", {"@/etc/os-release": ARCH}))
sys.exit(failures > 0)
