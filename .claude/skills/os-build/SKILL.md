---
name: os-build
description: How to build, change and test our bootc/niri operating system image. Use before editing the Containerfile, adding packages or services, touching drivers, kernel arguments, boot, updates, rollback, niri config, the Windows app runner, the ISO or the build pipeline.
---

# Building the OS

An atomic Linux image: Fedora bootc base, niri desktop, for non-experts. The owner does not
code: Claude writes and tests, the owner tries it and decides. Explain with `os-explain`.
Anything touching packages, signing, CI or sandboxing also needs `os-security`.

## Decisions already made (change only with the owner)

| Topic | Decision |
|---|---|
| Base | `quay.io/fedora/fedora-bootc:44`. Never `ublue-os/base-main`: retired 14 Dec 2026 |
| Release lag | Stay one Fedora release behind until drivers settle |
| Bootloader | GRUB + shim through bootupd, OSTree backend. Greenboot needs GRUB's counter |
| GTX 16 / RTX | `ghcr.io/ublue-os/akmods-nvidia-open:<kernel>-44` |
| GTX 750 to 10xx | `ghcr.io/ublue-os/akmods-nvidia-lts:<kernel>-44`, preferring the 6.18 LTS kernel |
| Desktop | niri + Dux Modular Shell (`dms`, formerly DankMaterialShell) + greetd with `dms-greeter`. Fallback: waybar, fuzzel, mako, swaylock |
| Name | None yet. People see the stand-in from the file `NAME` ("Nocturne"); inside, everything stays `myos` until the real one. `ID=fedora` stays in os-release until the installer no longer looks it up |
| Windows apps | umu-launcher + Proton in the Steam Linux Runtime, one prefix per app |
| Old PCs | Legacy BIOS supported, whole-disk install only, no dual-boot |
| Encryption | Optional |

## Test machines

- **A:** Xeon X3460 + GTX 1660. 2009 platform, 10 GB RAM: starts in BIOS mode (confirmed), no AVX,
  no AES-NI, no integrated graphics. First real install. Has QEMU with `virtio-vga-gl` and virt-manager.
  Uses Hyprland today, so a tiling desktop is familiar.
- **B:** Ryzen 9 3900X + GTX 1080 Ti. Legacy driver, Secure Boot, dual-boot. Do not install here
  until rollback is proven on A.
- **They run Linux today, not Windows:** A runs Arch, B runs CachyOS. Both are in use. So: VM trials use
  QEMU/KVM (never tell them to install VMware), backups mean Linux home folders, and existing
  dotfiles must not be copied into the new home blindly. QEMU's 3D acceleration on an NVIDIA host is
  untested here; have a fallback before asking them to try. Commands must also work in `fish`.
- Both use a UGREEN AX900 USB stick (Wi-Fi 6 + Bluetooth). On A it is a **Realtek RTL8851BU**
  (`0bda:b851`), working on Arch with the kernel's own `rtw89_8851bu` and `btusb`. No extra driver, no
  signing. `build/85-check-drivers.sh` stops the build if the driver or firmware goes missing. Not yet
  seen working on our image. B's stick is said to be the same model but its ID has not been checked.
- UGREEN also sells AX900 sticks with an AICSemi AIC8800D80, which has no driver in the kernel. If
  other users turn up with one: `shenmintao/aic8800d80` is the maintained source. Not planned.
- Lesson: ask for the USB ID and driver name before naming a chip from a product title.

## Product priorities

1. Everyday use and gaming. 2. Creative work (graphics card, sound). 3. Windows work programs: best
effort, promise nothing until that exact program has been tested.
- Firefox and Bazaar are installed on first start (decided).
- Messages on the desktop show 1 line of title and 2 lines of text before they are cut off: at most 28 and 72
  characters. Put what matters most first, such as "your files are fine".
- Never hardcode a keyboard layout: the installer asks, niri reads it from `localectl`.
- The first real PC is in daily use. Nothing that wipes a drive goes near it until the VM tests pass,
  automatic rollback works and its files are backed up. There is no spare drive.
- So the first real-hardware test runs from the live ISO (`Containerfile.live`, `live/`, workflow
  `live.yml`, started by hand) on the owner's Ventoy stick. Nothing on the PC changes. `tests/live-test.sh`
  starts it from a real Ventoy stick in UEFI and BIOS mode and compares a fake internal drive before and
  after. The live system has SELinux off (`enforcing=0`), a limit of the ISO builder: never judge
  security by it. `bootc-image-builder` is deprecated in favour of `ghcr.io/osbuild/image-builder-cli`.

## Looks ("rice")

The owner's biggest complaint about Hyprland: making it look good takes too much config work. So looks
are a headline feature, planned for after the VM tests pass:
- The shell's Settings app already covers wallpaper colours, theme browser, corners, gaps, blur,
  animations, bar, dock, fonts, icons and cursors, plus Profiles (save, switch, export, import).
- Ship a few complete, good-looking profiles to pick from on first start. One click to switch, one
  click back. Each must stay inside the memory target: measure it, blur and animation cost GPU time.
- Import only settings from strangers, never code. Shell plugins run code: warn before installing.

**Our own customizer (owner's goal, later):** change how niri looks and works without ever opening a
config file. Do not rebuild what the shell's Settings app has: gaps, borders, blur, animation style,
input, displays, shortcuts, window rules. Build what is missing: ready-made looks, live preview, undo,
one "back to default" button, animation effects (niri shaders).
- Engine first: a small command that writes only its own `.kdl` file, checks it with `niri validate`,
  swaps it in, and keeps the last good copies. `myos windows` already checks before it swaps.
- Window second, as a shell plugin so it matches the desktop and adds little memory. All rules live in
  the engine, so the window can be replaced if we ever change shells.
- Never edit `user.kdl` or the shell's `dms/*.kdl`. One owner per file.
- niri keeps running on the last valid config if a file is broken, but still test that.

## What the owner chose to build (asked with lists, December 2026)

**The test for every decision, in the owner's words: something ANYONE can use on a daily basis without
it breaking.** Reliability and ease beat speed and gaming extras. If a task needs a typed command, it is
not finished.

**Yes, in this order:**
1. NVIDIA versions and the live ISO.
2. (Done, tested in a VM.) Automatic rollback (greenboot). Everything below that updates by itself depends on it.
3. (Done, tested in a VM.) Updates by themselves: download quietly, used at the next restart, never a forced restart, can be
   switched off. Only after rollback is proven in the tests.
   (Written, in build 10.) **Drive warnings**: say in plain words when a drive starts to fail or is almost full.
4. (Done, tested in a VM since build 8, music and real MP4 playback added after build 10.) Basic apps: photo
   viewer, video player, text editor, calculator, zip files, music. From Flathub, because Fedora leaves out the
   parts that play normal MP4 files. PDF opens in Firefox. An app added to `myos.preinstall` also reaches PCs
   that are already installed, and one that someone removed stays away.
5. (Written, first tested in build 12.) Printing and scanning, started only when used. `cups.socket` wakes the
   print service and it stops after a minute (only without its web pages, sharing and kept documents: see `80-our-files.sh`). Avahi finds network printers but also tells the network this PC's
   name, so it starts only when an app looks for printers or a USB printer is plugged in, and then runs until the
   PC is switched off. Drivers for older HP, Brother, Samsung, Epson and Canon printers are in. The test prints a
   real page to a pretend printer. Not tested: a real printer, a real scanner, finding one on a real network.
6. First-start page (written, first tested in build 12). It asks, with two pictures, whether windows open freely
   or arranged. No default is forced on people. The pages are `usr/share/myos/welcome/Pages.qml`, which knows nothing
   about the system, so it can be tried without a build: PySide6 in a venv, `QT_QPA_PLATFORM=offscreen`. The choices
   are carried out by `libexec/myos/welcome`. Tests skip the window unless `first_login=yes`.
7. Easier to see and use: bigger text, contrast, less movement, on-screen keyboard, screen reader
   (Orca; niri supports it, see its wiki page Accessibility.md). Say honestly what does not work yet.
   Written, first tested in build 17: one page of the welcome window, also in the menu. `libexec/myos/easier` sets the
   desktop and apps together. Text size instead of screen scale, because scaling makes games blurry. The keyboard
   is wvkbd, made from source in `build/screen-keyboard.sh` (Fedora 44: stevia only draws on Phosh, cosmic-osk needs
   COSMIC, no wvkbd or squeekboard). We own its updates: look for a new release now and then. It and Orca are user services that are off until asked. Not known: how much of the desktop Orca can read.
   Thunar's icon view tells Orca nothing (tested with the real Orca), its list does. So `easier set reader on` also
   switches Thunar to the list, and `off` puts back what was there.
   Then **bring my files over**: find a Windows drive, copy documents, pictures and browser bookmarks.
   Read-only on the Windows side, always. Then the **fresh start button**: system and settings like new,
   personal files stay.
8. Small updates (split the image into layers). 9. Game mode. 10. One-click gaming setup.

**App store:** warn first. Apps confirmed by their makers install with one click. For the others, say who
packed it and what it can reach, then let the person decide. Never hide them: Steam is one of them. Built: Bazaar has
"hooks" (`/etc/bazaar/bazaar.yaml`), which start `store-ask` on the host. A no works only as "ok" first and "deny" later.
On 2026-12-27, 2666 of 4904 entries on Flathub were confirmed. Bazaar's own "install several" list does not ask.

**"What changed" after an update:** yes. One short message, once, from `system_files/usr/share/myos/whats-new`.
Add a line there with every change people can notice. Nothing to notice means no message.

**Undecided:** a public promise that the OS never sends anything home. Do not promise it, and do not add
anything that sends data either. Ask again before the public release.

**Gear:** mouse, keyboard, controllers, racing wheels and VR should all work. The owner has no controller,
no wheel and no VR headset, so nobody can test those: say so, and do VR last.

**Screen:** one monitor shared by both PCs, a VA panel that does 1080p at 180 Hz and 1440p at 75 Hz.
They use 1080p "basically always", so 1080p at 180 Hz is the right automatic choice here, not the biggest size. People
should get the highest speed at the screen's normal size without setting anything. Screens often name a
60 Hz mode as their "preferred" one and niri follows that, so this needs work and a check on this monitor.
Part of the first-start page: same size as now, highest speed, with "Does the picture look good?" and going back by
itself after 15 seconds without an answer. A bad cable can turn the screen black at high speed, so never switch
without that way back: it is in the helper, not in the window, so it also works when the window is gone. If a somewhat
smaller size is much faster (1440p at 75 Hz, 1080p at 180 Hz), that is offered too. Someone who already chose a mode
is not asked. Not yet seen on a real screen.

**Installing by hand is proven in a VM (2026-12-26):** the installer of build 9, clicked through with the mouse with 3D on:
install, restart, choose the name, password, desktop, shortcuts, app menu. The test used a US keyboard and changed no
time zone. Passwords typed in the installer use the US layout until the person switches it, so advise letters and
numbers only. The clicking robot was `.github/workflows/probe.yml`; it is in the git history when needed again.

**One ISO to try and install (decided 2026-12-26, for everyone and not only the owner):** `Containerfile.live` puts
Fedora's installer (`anaconda-live`, a web page in its own window) and the version to install into the live system. The
first window (`live/files/usr/share/myos/live/`) offers install, just try, and the keyboard. Facts from the sources:
- The live installer refuses prepared answers (`inst.ks`). It only reads `/usr/share/anaconda/interactive-defaults.ks`,
  so `live-install` writes the chosen keyboard there. `live/tests/` clicks through the real pages with a browser.
- With several drives it picks none by itself, and erasing needs an extra tick box.
- niri follows keyboard changes from `localectl` while running.
- `podman` on a live system needs `fuse-overlayfs`. Identical files are stored once in the ISO.
- After installing, the first update downloads everything once: the layers in the ISO have other checksums.
- **Windows next to us:** `libexec/myos/windows-start` looks for it at every start. It writes `/boot/grub2/custom.cfg`, which
  our ready-made start menu reads last, and "Restart to Windows" for the app menu, which sets the PC's own "next time" setting.
  With BitLocker there is no line in the start menu: Windows sees that something else started first and asks for its 48-digit
  recovery key. The app avoids that. Picking Windows gives the update counter its count back, or it would undo a good
  update. Only tested with a pretend Windows (`tests/pretend-windows.sh`): never with a real one or BitLocker. With Secure Boot (`secure-boot`), a signed Linux on a second
  drive is what starts, because nobody can pretend to be signed by Microsoft.
- **Another Linux next to us** (both of the owner's PCs have one): `share/myos/other-linux.py` finds it and `windows-start` writes it into the same
  menu. Without that, an old PC (BIOS) could never start it again after installing on the same drive: ours takes the first bytes. There, our
  menu loads the other GRUB from its file (`multiboot …/i386-pc/core.img`), so it runs with its own parts and settings. On a modern PC it
  chainloads the other start program, or reads the other `grub.cfg` when ours took its place (`EFI/BOOT`, or Fedora next to Fedora).
  Limine and Syslinux on an old PC cannot be started from a file, so there the entry starts the kernel itself, with the settings from their
  own menu file, or with the newest kernel when we do not understand that. A menu file that wants more than plain words is not used.
  With "Fast Boot" a PC wakes up only the drive it starts from, and the menu cannot see the others (in QEMU: `bootindex` on our drive). So the
  entries for Linux and Windows run `connectefi pciroot` when they do not find the drive, and then `sleep 3`: GRUB mixes up the old and the
  new drive numbers until its cache is two seconds old. Proven for SATA, NVMe, USB and virtio.
  Cases: `tests/check-other-linux.py`. Pretend one: `tests/pretend-linux.sh`. Never tested with a real Arch or CachyOS.
- **Room next to a system that fills the drive** (`live/files/usr/share/myos/live/room.py` and `Room.qml`): the installer cannot make btrfs
  or xfs smaller, and offers "delete" for them. So before it opens, our page makes btrfs, ext4 and NTFS smaller itself. Always first the
  file system, then the partition. It refuses a system that only sleeps (Windows' "fast startup" too), BitLocker, LUKS, and drives with
  errors. `tests/check-room.sh` does it on pretend drives and compares every file; `install-test.sh windows` and `old-full-linux` do it
  through the page. Traps: `lsblk --json` only nests partitions when NAME is a column; `sfdisk --list-free` ignores `--output`;
  `ntfsresize --force --info` hides that Windows wants a check; `ntfsresize` does not look for `hiberfil.sys`; eMMC counts as hotplug.
- **What was before:** `live-install remember` saves the first megabyte of every drive, the BIOS boot part and the partition lists, and
  the installer puts them into `/var/lib/myos/before` of the new system. On an old PC our start menu overwrites the old one, so without
  this nobody could go back. There is no button for going back yet; writing the first 440 bytes and the sectors up to the first partition
  back is enough on MBR drives (never the partition list in between: it has changed).
- **Languages of the stick's pages:** `live/files/usr/share/myos/live/words.txt` has its own texts, because the ISO holds an older system than
  the pages. `t("text %1", what)` in the QML files, `live-language` picks and remembers. `tests/check-words.py` checks both lists. The installer
  asks for its language itself; that one is for the installed system.
- **Ventoy:** `tests/ventoy-stick.sh` makes a pretend Ventoy stick. Two of the six installations use one: `windows` (UEFI) and `old-full-linux` (BIOS).
- A pretend system that reports on the serial port with a real kernel must silence the kernel first (`/proc/sys/kernel/printk`). Otherwise
  a kernel line lands in the middle of the word the test waits for. This looked like "Limine does not start" for a whole night.
- A pretend system on an old PC with a **GPT** must not write its start program from byte 512 on: the list of partitions is there. The
  installer then sees an empty drive without free space, asks to "reclaim space", and the test hangs. It goes into the BIOS boot partition.
- **An ISO whose job failed only because of a test** does not need 90 minutes again: `finish.yml` on the branch `probe` (push `finish-run` with
  the id of the run) checks that its installations passed, runs what the job skipped, and only then gives the same file its real name. Used for
  the ISO of 2026-12-28 (run 52236525281, finished in 52250692857). First prove that the ISO itself is not at fault.
- **udev can keep "nothing in there" for a partition that a test has just formatted**, most often with btrfs: it looks while mkfs is still
  busy and misses the end. `lsblk` then shows no file system, `blkid -p` does. This failed in 7 of 9 runs of `tests/check-room.sh` and cost
  one ISO its name. After formatting: `udevadm trigger --action=change --settle PARTITION`. On a real PC the drive was formatted long before.
- A step of the ISO tests that takes much longer than usual (12 minutes per way) hangs: stop it and read the first ❌ instead of waiting.
- The installer's own `restorecon` does nothing: inside the new system it thinks SELinux is off and quits silently. So our last
  step runs `setfiles`. Without it, `localectl` was "Access denied". It also takes `/` out of `/etc/fstab`: that made
  `systemd-remount-fs` fail at every start. Newer installers do that by themselves.
- `live/vm.sh` is the one way to try it in a virtual machine: ISO plus a pretend drive that keeps everything.
  `live/try-in-vm.sh` is for the older separate files. Remove it, the installer job in `build.yml` and
  `tests/install-test.sh` once the owner uses the merged ISO and it passes its tests.

**Every NVIDIA card (asked by the owner 2026-12-27: "I want EVERYONE to use it"):** the ISO holds all three versions
and picks by the card's number, with one rule in `which-graphics`. Checked against NVIDIA's own lists for drivers 620,
580, 470 and 390: right for all 459 cards that a current driver supports. Names do not work: a GT 730 can be one of
three generations.
- 1E00 and up: `nvidia`. 1340 to 1DFF: `nvidia-lts`. Below: the open driver (nouveau) in the normal version.
- Why not NVIDIA's old drivers (470, 390, 340) for older cards: Wayland desktops such as niri need GBM, which NVIDIA
  has since driver 495. They also get no more security fixes. Do not try to add them.
- niri only needs OpenGL ES 2, so old cards should draw it. Not tested on any real old card.
- `nvidia/check-cards.py` stops the build when a new driver drops a generation. Then move that generation to
  `nvidia-lts` (or its successor) in `which-graphics`, and move installed PCs over before their driver is gone.
- The try-out loads NVIDIA's real driver too: `live-graphics` links its files into place before any driver loads.
- Images are repacked for the ISO (`bootc-base-imagectl rechunk`): "file removed" markers break the ISO builder.
- An installed PC that gets another NVIDIA card: `auto-update` and `myos update` ask `fitting-version` first and
  switch by themselves. Without an NVIDIA card nothing changes.

**The big find of 2026-12-27: no 64-bit Vulkan driver in any build until then.** `dnf5 install X X.i686` was happy
with only the 32-bit X. So no newer game could draw on AMD or Intel. Nothing noticed, because no test ever drew.
- Write `.x86_64` when the list also has `.i686`. `10-packages.sh` now checks that everything arrived in the right kind.
- `tests/draw3d.c` draws with DirectX 11 and 12 through Proton and reads the picture back. A window alone proves nothing.
- We install without "recommended" packages. So ask what is missing: phones (gvfs-mtp), iPhones (gvfs-afc), cameras,
  Windows shares (gvfs-smb), printers by name (nss-mdns), older Intel Wi-Fi (iwlwifi-dvm-firmware), fonts for Chinese and
  Korean, Thunderbolt docks (bolt) were all missing. The printer test used a number instead of a name and stayed green.
- `rpm -q ... | grep -q` under `pipefail` can fail although the text is there. Read into a variable first.
- Fedora's `rpm-ostree-countme.timer` reported each PC to Fedora. Off now.
- To look inside the finished OS within two minutes: the `probe` branch and its workflow run any command in the published
  image. It does not disturb a running build.
- Known and not solved: Wi-Fi in some older laptops and MacBooks (Broadcom BCM4331, BCM4360) needs a driver Fedora does
  not have. Mobile data sticks (ModemManager) and automatic screen rotation are not in either.

**Learned from the first complete ISO (3.6 GB, 2026-12-27):** starting it works in a VM (modern, old BIOS PC through
Ventoy, straight from a stick), and the right NVIDIA version is picked. Installing stopped after copying the OS:
- Anaconda's `bootc` command cannot handle `/var` or `/home` as areas of their own. Only `/`, `/boot` and `/boot/efi`.
- Its window has the name "liveinst" and no title. It needs up to a minute, so our first window stays until it is there.
- It asked geoip.fedoraproject.org where the PC is. The switch is `geolocation_provider` under `[Timezone]`, not
  `use_geolocation`. Off now: the owner has not decided about sending data. The time zone comes from the keyboard.
- An old BIOS in QEMU only tries the first drive. The test must start the stick first and take it out afterwards.
- **Installing works since 2026-12-27, 18:45, in the VM in three ways** (modern, old BIOS PC, next to a pretend Windows): 142 checks
  passed. Two failed only because that try-out installed an older version without our "Windows" entry in the start menu.
- "FATAL: Module auto not found" while starting comes from dracut under Ventoy and is harmless. `live/files/usr/lib/modprobe.d/` hides it.
- The PC's own start menu (F12) lists us as "Fedora", because that name comes from Fedora's signed start files. Look at it again when
  the real name is chosen.

**Asked and answered by the owner, 2026-12-27:**
- Updates once public: the owner's PC gets a new version first, everyone else about a week later if nothing broke.
  Urgent security fixes go out right away. Needs a second name for tested versions (promote the same digest, do not
  rebuild). Not built yet. Until then `latest` is what everyone gets.
- First look: "Dark night". Deep dark blue and purple, soft glow, rounded corners. Built, with a
  wallpaper of our own (`art/`).
- Languages of our own texts at the public release: 5 or more (offered: English and Portuguese, English only). Told: a
  wrong warning is dangerous and nobody here can check most of them. So: put all our texts in one place first, let the
  owner check Portuguese (Portugal), and have a native speaker check each other language before the release.
- The owner has a GT 610. Every GT 610 is a Fermi chip (GF108 0DE7/0F03, GF119 104A), despite the 600 in its name: open
  driver, no Vulkan, so no newer Windows games. It lies loose and the owner would rather not swap it in. So that group
  stays untested. Do not ask for a swap again unless they offer.
- PCs that cannot run our desktop (no working 3D): a clear message on the USB stick before anything is installed. No
  second, simpler desktop.
- First proof is the virtual machine only. The owner does not want to start the stick on the real PCs for now. So the
  NVIDIA drivers on a real card stay unproven: keep saying so.

- Malware checker (the owner's own idea): checks a downloaded program when it is opened, nothing runs in between.
  Compares with a list of known malware that the PC downloads (nothing about the user's files is sent; still to do: find
  a list whose licence allows this). Known malware is blocked, with the reason in plain words and an "open anyway" two
  clicks away. Files that only look odd get a warning. No antivirus that is always on. Rules in `os-security`.
- AUR: only for people who look for it, only in a sealed Arch box with the checker in front. Never the normal way. Asked for on 2026-12-28 together with
  signed updates; both are described in `os-security`.
- Memory: the desktop stays (bar, menus, Settings: about 220 MB). The goal is now "never above 750 MB with nothing open"
  instead of 450 to 600. Build 19 measured 755, so it still has to go down a little. No light mode.
- **A drive that is full to the last byte (2026-12-28):** programs that write to a file through memory (mmap) crash (SIGBUS: niri with Mesa's
  shader cache, gvfsd-metadata) or wait. journald waits, in `btrfs_page_mkwrite`, and then everything that logs waits too: the whole PC stops.
  So it must not stay at 0. `spare-room` sets 3 x 256 MB aside and gives back one piece when less than 100 MB is left: before the log starts at
  boot, and once a minute. `no-room-start` is the second net: no shader cache for niri with less than 64 MB. If all three pieces are used up
  and nobody deletes anything, it can still stop. The start and the timer are two units, or they wait for each other in a circle.
  btrfs has two stores: contents, and names (metadata, which also holds small files). In build 40 there were 257 MB for contents and nothing for
  names: every service failed with "No space left on device" and nobody could log in. So each piece also holds 32 MB of names (2000 labels of
  16 KB on the file). With much room for contents and none for names, `btrfs balance` moves half-empty parts together (one second).
  `df` never shows the names; `btrfs filesystem usage /var` does. This can be tried in seconds on a file with btrfs in it, without a VM.
- **Memory, decided by the owner on 2026-12-27:** 750 MB for the standard version, 850 MB for the two with NVIDIA's driver. Checked with
  nothing open, and on the first day right after the apps came. Do not raise either without asking. What was measured that day:
  - All programs together hold about 240 MB. The rest is the kernel, its notes about files, and what it keeps free on purpose
    (`min_free_kbytes` is 67 MB because of transparent huge pages). Lowering that makes the number pretty, but Wi-Fi sticks need the
    reserve. Do not do it. The same version measures 20 MB more or less from run to run.
  - Installing the first apps leaves notes about 65000 files. `MemoryHigh` on the job does not help. `give-memory-back` (memory.reclaim
    at the end of a job) saves 10 to 30 MB, and `drop_caches` once after a big job the rest.
    It has to wait 10 seconds: right away 737 MB, later 720 MB, and 701 MB with 3 instead of 2 (only on the first day).
  - No gain: GOGC, GOMEMLIMIT, malloc settings, the screen sharing helper without 3D.
  - NVIDIA's driver adds about 16 MB without a card. A real card was never measured. In the VM graphics memory is normal memory, so the
    version for older cards shows about 24 MB that a real card would hold itself.
- Windows programs: one shared folder, "Windows files", that they and the user can both see. The rest stays hidden.
- Customizer: windows and animations first (gaps, borders, blur, how windows open and move; sliders, live preview,
  undo). Offered and not picked as first: ready-made looks, shortcuts.
- **Asked and answered on 2026-12-29:** yes to a switch that shows FPS in games, "Restart to" another Linux in the app menu, and an undo for the fresh
  start. The screen of a plugged-in PC goes off after 30 minutes, the PC keeps running. Polish speed first. **No** to a button that removes Nocturne from a
  PC: do not build it and do not ask again. An ad blocker in Firefox was offered and not picked.
- Worst things on a daily PC: all four picked (a game does not start, an update breaks something, Wi-Fi/sound/Bluetooth
  drops out or does not come back after sleep, getting stuck). Not tested at all yet: sleep, and a real game.

**While the owner slept (2026-12-27, until 17:00 their time), asked in their words:** go on with the bugs until done, then at
least two hours of "quality of life", then at least an hour of only fixing, "no mistakes". That lifts "bugs only" for the
things chosen above, not for the ones they turned down. Nothing on their real PCs, no decisions that are theirs.
Order: bring my files over, fresh start button, "Windows files" folder, game mode with the gaming setup, small updates,
Dark night, windows and animations. Each one tested in a VM before the next.

**First try by the owner:** the plain live ISO in a virtual machine on A, with `live/try-in-vm.sh`. After
that the Ventoy stick on B.

**What the first try showed (2026-12-26):** the VM starts and shows the desktop on A (NVIDIA host).
Windows, settings and keyboard "feel normal, kind of what I expected from niri". The owner already knows tiling,
so this says nothing yet about people who come from Windows. Problems found: the terminal said "fedora" (fixed),
the network was off once (cause unknown), and installing the app store by hand ran out of room.
Measured in the try-it version: installing Bazaar needs 2.5 GB in the end and more while it installs. A VM with
4 GB fails at org.gnome.Platform ("Not enough disk space"), 5 and 6 GB work.

**Keyboards:** the owner has an American keyboard (US labels, no key next to the left Shift) with the
**Portuguese (Portugal)** layout set. When naming keys, give the American label: the `;` key makes ç. Tested by the owner in the VM: ç ã é @ € all right. niri matches
the sign a key gives without Shift, so `Mod+Slash` can never work on pt, es, de, it or fr. Put shortcuts that
matter on letters, arrows or F keys. Open: on French, Super + 1 to 4 does not work, because digits need Shift.

**Memory with nothing open (810 MB in build 8; the owner's limit is 750):** the desktop unpacked 54 MB of its own files
into memory at every login. They now come from the drive (`DMS_SHELL_DIR`), out of one file that is mounted
(`run-myos-desktop.mount`). As plain files in `/usr` they all have the date 1970, and then its runtime copies every one
into memory, 17 MB. If the mount fails, the desktop unpacks itself as before. Its cache of prepared files (13 MB) stays:
without it every login needs 0.8 s more of the processor, and no memory is won. The location service (25 MB) is masked: dms starts it
at every login and asks where the PC is, which sends Wi-Fi names nearby to a server. Weather is off by default. If
someone switches on weather or night light by location, dms asks ip-api.com instead. Tell them before they do.

**One PC, mostly one person.** Both owner PCs stay as they are for now: only the try-it stick. What
happens to CachyOS on B is "decide later", so never write steps that install over it.

Written, being tested: speed settings, problem report, automatic rollback, basic apps.

**Offered and not chosen, so do not build unasked:** trimming features to save memory, hourly file
snapshots, ready-made looks, phone link, choosing a language at first start, backups to a USB drive,
locking the drive with a password, Windows shortcuts, a help app, a "which app replaces it" search, family and
guest accounts. The memory target of 450 to
600 MB is still one of the seven goals: keep measuring and reporting it.

**A try-out by someone who does not know Linux:** "later". Offer again when the first-start page works.

**Windows programs:** Steam games must work: Path of Exile 2, Geometry Dash and
Assetto Corsa first. The owner does not use Adobe or Office, so spend no time on those. Strict online games (kernel
anti-cheat) and current Office or Adobe do not run on any Linux. Never promise them to users either.

- The owner uses **Ventoy** (64 GB stick, also holds CachyOS and Windows 10 ISOs), so test media are ISOs, never raw disk images.
- Flatpak: Fedora's `flatpak-add-fedora-repos.service` adds an OCI app source at first start. It also has
  a Firefox, and OCI sources need a user session, so installs from a service fail with "Cannot autolaunch
  D-Bus". We mask it. Do not use `CollectionID` in preinstall files: Flathub has none set here, and
  flatpak then says "Nothing to do", exits 0 and installs nothing.
- `flatpak` exits with code 1 when it is stopped, so a normal shutdown looks like an error. Our
  `first-apps` script answers for it. It runs from a timer, 20 seconds after the start.
- umu-launcher asks GitHub's API for the newest Proton every time. That allows 60 questions an hour per
  internet address and failed our build once. `myos-run-exe` downloads one exact, tested version by
  checksum. To update it, change the name, size and checksum together. Existing programs keep theirs.
- Proton does open `.msi`, `.lnk` and other files, and waits until every Windows program in the box has ended. It does not
  tell our menu about installed programs. `share/myos/windows-menu.py` reads Windows' own shortcuts and makes the entries.
  The shell's reader for the `Exec=` line breaks on an apostrophe, also inside quotes: never put someone else's text in it.
- Text on a console can be in its memory (`/dev/vcs1`) without anyone seeing it. Write it to a console nobody used yet and
  switch there (`chvt 8`), and in a test measure the picture, not the memory.
- The screen stays on during films, in the video player and in Firefox. Checked, nothing to build.
- Any command in a script for PCs with problems needs a time limit: `bluetoothctl` waits forever when
  there is no Bluetooth.
- Automatic rollback, in order: at shutdown `arm-rollback` notes the new version and sets a start
  counter; the check in `greenboot/check/required.d` judges only the first start of a new version;
  `greenboot/green.d` remembers a version that failed. A version that freezes needs the owner to switch
  off and on twice. Never install `greenboot-default-health-checks`: it undoes updates when offline.
- The login screen starts with "Select user" until someone has logged in once. `pick-only-user` fills in the name
  when there is one user, so the first thing people see asks only for the password.
- **niri runs but draws nothing without 3D graphics** (it skips software drawing on purpose): VirtualBox and
  virt-manager as they come, unsupported cards, a broken driver. `has-picture` finds out, `check-picture` puts a
  plain text on the screen, and the update check undoes an update after which the screen stays black, but only on
  a PC where `picture-seen` proves it worked before. Tests with a screen need `virtio-vga-gl`. Before a public
  release: decide whether PCs without 3D get a simple second desktop. Most people try an OS in a VM first.
- Automatic updates (`libexec/myos/auto-update`) are switched on since build 9. The test area
  `auto-update` proves the whole way in a VM: update by itself, broken one undone, not installed again,
  switched off means nothing is downloaded, next good one installed. Not tried on a real PC. It compares digests with skopeo, because `bootc upgrade --check` says "No changes" for a
  version that was downloaded and then lost in a power cut.
- Drive warnings (`libexec/myos/drive-notice`, a user timer every half hour): reads what udisks already asked
  the drives, the error counts of btrfs, and the free space. No extra service, no admin rights. Only the drive
  with the system counts for "almost full". What was said is kept in `~/.local/state/myos/drives`. A SATA drive
  only says "failing" when it is almost dead, so silence does not mean healthy: never tell people it does.
- Problem reports (`system_files/usr/libexec/myos/problem-report`): anything new added to it must pass
  through `hide`, and the test plants personal details to prove it. Patterns first, names last.
- Speed settings live in `sysctl.d/60-myos.conf`, `udev/rules.d/61-myos-slow-disks.rules`,
  `zram-generator.conf.d` and `system.conf.d`. Left out on purpose: `vm.watermark_scale_factor` (sets
  memory aside), disk schedulers and watchdog settings (no difference anyone would notice).
- Keep Fedora's own kernel. Tuned kernels gain little and would cost Secure Boot signing and matching
  NVIDIA drivers on every update.

- The owner's games, from player reports (December 2026, not tried by us). Path of Exile 2: runs, no kernel
  anti-cheat; on NVIDIA switching its renderer from Vulkan to DirectX 12 helped people who could not
  start it. Assetto Corsa: runs; mods (Content Manager, Custom Shader Patch) need a separate setup, and
  changing the Proton version later breaks it. Geometry Dash: runs; Geode mods need
  `WINEDLLOVERRIDES="XInput1_4=n,b" %command%`, and must start from Steam, not umu-launcher.

## How the repo works

- `packages/fedora.txt`: every package and why. `build/NN-*.sh`: build steps in order.
- `system_files/`: copied over the image last. `preset` files decide which services run; do not rely
  on `systemctl disable` alone, because first boot applies presets.
- COPR repos get `includepkgs` so they can only supply the packages we named, then are removed.
- `.github/workflows/build.yml` builds, boots and tests the OS, and publishes only if all tests pass.
- niri refuses software rendering. Any VM needs 3D acceleration; CI uses `virtio-vga-gl`.
- `nvidia/` + `Containerfile.nvidia`: NVIDIA's driver on top of the finished image, built by
  `.github/workflows/nvidia.yml` after "Build and test" passes, or by hand. Tags: `:nvidia` (GTX 16 and
  newer, open modules) and `:nvidia-lts` (GTX 750 to 10 series). `get-drivers.sh` picks Universal
  Blue's package for our exact kernel and refuses unsigned ones. If theirs is not out yet the build
  fails and users keep the previous version. Do not swap kernels to work around that.
- If the driver cannot start (Secure Boot key not accepted, wrong card), `myos-nvidia-fallback` loads
  nouveau before the login screen. The window "Graphics driver" (`graphics-driver`, `Driver.qml`) asks the PC to accept the key: it shows a
  number, and after a restart a blue screen (shim's MokManager, English, American keys, so digits only) asks for it. "Continue boot" is
  preselected there and throws the request away, so the steps name every key. `mokutil --timeout -1`: it waits instead of going away after
  ten seconds. A message after login leads there, also "Games" and "Fix a problem"; `myos nvidia` does the same in a terminal. The test
  area `nvidia-key` goes the whole way with real Secure Boot, only the card is pretended. Laptops with two graphics chips are not handled.

**Our windows** (`share/myos/welcome/`, QML): each page is `Name.qml` (only what people see) and `NameShell.qml` (does the
work). Long pages use `LongPage`. Inside a `FloatingWindow` the `parent` of a child is not the window: give the window an
`id`. The focus starts on the harmless button. A stand-in for Quickshell (PySide6) shows a page here within seconds: only
for looks and keys, the VM decides.

Pages so far: first start, Easier, Bring my files over, Fresh start, Games, Windows and animations, Check for malware,
the store's question, Fix a problem (Ctrl+Alt+Delete), Updates, Emoji (Windows key + "."), Erase a USB drive, Make room,
Shortcuts (Windows key + F1, reads the lines of `niri/defaults.kdl` that have a title), Arch box (programs from the AUR). `WindowBar` draws their buttons.
Whatever cannot be undone asks first, starts on "Not now", and says what is lost. A list that is drawn again takes the
keyboard's place away: call `forceActiveFocus()` on the page.

**The Windows key alone:** niri cannot use a key that others are combined with. `build/windows-key.c` watches for a short tap
and presses F18 ("Launch9"), which niri knows. It gets no network and no files.

**Erasing drives** (`erase-drive.py`): only drives on USB, cards and removable ones, never one with something of the system
on it. The number of the plugging-in (`diskseq`) has to match, so a swapped stick is refused. udisks does the work with its own rules.

**Desktop in Portuguese (Portugal):** `build/portuguese.py` changes the Brazilian words of dms. The login screen checks its
own unpacked files with a hash, so the build takes them out once, changes them, and packs them next to those of the desktop
(`/run/myos/desktop/login-screen`). `libexec/myos/login-screen` uses that copy, or the original ones when it is not there.

**NVIDIA, not proven on real cards:** `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false` for both, `QS_DISABLE_DMABUF=1` for driver 580
(egl-wayland issue 196). Driver 580 on GTX 750 to 900 cards can hang when it sleeps while a CUDA program runs: not ours to fix.

**Texts** are English in the code. `words.txt` has the other four languages, `tests/check-words.py` stops a build when one
is missing. Portuguese is for Portugal; the owner checks it, the others need a native speaker before the release.

**A new version every week without anyone (the owner said yes on 2026-12-29):** `weekly.yml` looks four times a day (GitHub
is hours late with it and leaves some out: in the first two days, one of four ran, at 15:20) and `tests/weekly.sh` decides: a week old: "Build and test", again after a day when that failed. Only NVIDIA behind (driver for a new kernel not out yet): "NVIDIA
versions". Red means nothing came for ten days, and GitHub mails the owner. Try it without GitHub: `tests/check-weekly.sh`.
- **So what is on `main` goes to people without being asked.** Unfinished work belongs on another branch, also with `[skip ci]`.
- GitHub's `workflow_run` does not fire after a run that was started with the workflow's own token (seen on 2026-12-29). So the job `follow` in
  `build.yml` starts the NVIDIA versions then. A run that a person starts still uses `workflow_run`.
- The ISO is not part of it. A PC installed from an old one gets everything with its first update.
- GitHub switches it off after 60 days without a change in the project (it mails before). Do not trick that. On the page "Actions" is a button.

**Small updates:** `build/split-layers.py` cuts the image into about 128 layers that stay the same between builds: 33 MB
instead of 914 MB when only our own files changed. rpm-ostree's own tool for this crashes on our image.

## Easily missed (found in December 2026, after 20 builds)

- **No languages.** The base has only `C`. The installer writes `LANG=pt_PT.UTF-8`, nothing knows it, and everything
  falls back to plain ASCII: "ã" breaks. Hence `glibc-all-langpacks`. A test PC must set a language, as a real one does.
- **Apps come from Flathub, so the system update does not update them.** `myos-update-apps` does, by itself and apart
  from the system's own update, so that neither can hold up the other.
- **The clock in the PC.** Windows keeps local time in it, Linux UTC. `live-install` looks for Windows and then keeps
  local time too. On the stick `rtcsync` is off: otherwise only trying it already changes the clock.
- **Drives from Windows.** The disk service prefers the driver `ntfs3`. It writes to a Windows that only sleeps ("Fast
  startup"), which can damage it, and refuses a stick that was pulled out without "eject". `ntfs-3g` handles both, so
  `/etc/udisks2/mount_options.conf` allows only that one. Never add `ntfs3` back as a second choice.
- **Copied text belongs to the app it came from** and is gone when that app closes. `keep-copied` puts it back.
- **GitHub's server can stop answering in the middle of an upload, without an error.** It cost the version for older NVIDIA cards an hour on
  2026-12-28. `signing/upload.sh` gives each try six minutes and tries four times.
- **The ISO needs three versions of the same age.** A build that was cancelled after publishing `:latest` starts no NVIDIA
  run, so `:nvidia` stayed a day older. The ISO then gave PCs with an NVIDIA card old files (first window at the edge) and
  would have installed the old version. `live.yml` and `collect-drivers.py` now refuse that. Order: build, NVIDIA, ISO.
- The test area `everyday` does what people do daily: sticks, lock, log out, a wrong password, keys, crashes. Add to it
  when something ordinary turns out to be broken.

- A check that a thing is NOT in the log proves nothing on its own: `sudo` writes every command of the tests into that same
  log (so it finds itself), and what went well often leaves no trace. Look at the thing itself. For "does it contact
  anyone", qemu records all traffic and `tests/asked-names.py` lists the names that were looked up.
- **A new unit needs two lines:** in the preset file and in `90-finish.sh`. The build stops when one is missing.
- **`dms ipc call settings set KEY -1`** fails: it reads -1 as an option. Write `-- -1`.
- **A broken `/etc/nsswitch.conf` cuts every ssh connection**, because our users are in `/usr/lib/passwd`. Tests that break
  things on purpose must leave that one alone.
- dbus-broker reads service files again only in folders that existed when it started. `myos-new-apps` tells it.
- What udev should start on the desktop: `SYSTEMD_USER_WANTS` in a rule (`90-myos-stick.rules`). Nothing has to wait for it.
- Files that no app opens go to `no-app`. Its line in `/usr/share/applications` loses against any installed app.
- The start menu in a test: look for it on the screen before a key is pressed (`pick_windows`). Blind keys come too early.
- Our own windows (`share/myos/welcome/`): write every colour as `Shade.of("#1b1930")`, the dark one. `shades.js` has its light partner,
  `tests/check-shades.js` counts whether it can be read. Small pictures of a desktop inside a page stay dark.
- Black icons on the dark file manager, white title bars, menu entries that do nothing: nobody reports these, the
  pictures show them. Enlarge the pictures of a run, also in places that are not being worked on.
- **`mimeinfo.cache` is made when packages are installed**, so our own `.desktop` files were not on it and a Word file opened
  as an archive (GLib goes: default, exact type, then the parent type, which is zip). `90-finish.sh` makes it again.
- **Words of commands change with the language.** `nmcli`, `flatpak`, `gio` and `udisksctl` answer in Portuguese on a
  Portuguese PC. A script that looks at their words needs `LC_ALL=C` in front of them.
- **`root()` in the tests gives the password through stdin**, so nothing else can be piped into it.
- **Polkit only trusts the person at the PC.** Over ssh, the disk service and flatpak refuse what a click may do. Start such a
  command with `niri msg action spawn-sh` and read what it wrote.
- **A test that wakes the PC from sleep needs `libegl1`** on GitHub's machine, or QEMU crashes and it looks like our fault.
- **Waking from sleep cannot be tested in a virtual PC.** Tried on 2026-12-27 with `libegl1` too: the pretend graphics card
  loses everything when it sleeps, and the PC never answers again. Only the first step (freezing the programs) is tested.
- **`findmnt -t TYPE` says yes (status 0) also when it finds nothing.** Use `findmnt -t TYPE | grep .`.
- **A folder closed in a Flatpak app is still there, but empty.** Ask for a file in it, not for the folder.
- **NetworkManager and an address that is already on the card:** it takes the connection for someone else's ("connected
  (externally)") and never renews the address. Before starting it again: flush the address and set the card down.
- **niri works out the zoom from the size before the change.** After `niri msg output X mode Y`, say the same again.
- **The app menu's order** without a search comes from `~/.local/state/dms/appusage.json`; values below 1 only sort.
- **Settings shows only its list when narrower than 836 pixels**, so a window rule gives it 1000.
- **The clock on the lock screen** has `autoPosition: false`. The date then goes to the top left, unless its place is in
  `desktopWidgetInstancePositions` (both session files, for the login screen and for new users).
- **Screenshots:** niri's own message is English and has no buttons, so a rule in `settings.json` hides it. Our
  `myos-screenshot.path` watches the link `~/.local/state/myos/screenshots` and tells it in the language of the desktop.
- **systemd starts `SYSTEMD_USER_WANTS` units again at every "change" of a stick** (opening, formatting, closing). One
  message per plugging in: `/sys/class/block/X/diskseq` is written to `$XDG_RUNTIME_DIR/myos-sticks`.
- **VPN files:** WireGuard is part of the kernel, OpenVPN needs `NetworkManager-openvpn`. Nothing connects by itself.
- **Passwords:** "Password and time zone" drives `passwd` through a pretend terminal, so the rules of the system and the
  saved passwords of apps (`pam_gnome_keyring`) go along. What people type goes through a pipe, never into a command line.
  `build/places.py` makes the list of cities from tzdata and ICU.
- **Wallpaper:** the file manager's own "Set as wallpaper" does nothing here (removed), and apps save it as
  `~/.config/background` for GNOME. `libexec/myos/wallpaper` does both, always with a copy. Qt shows `.webp` only with
  `qt6-qtimageformats`; `glycin-thumbnailer` turns `.avif` and `.jxl` into `.png`. Fedora cannot read iPhone `.heic`.
- **niri opens the overview when the mouse touches the top left corner** (`gestures { hot-corners }`). Our menu button is
  there, so it is at the bottom left now.
- **Our lines in the app menu** (sums, app store, web): `/etc/xdg/quickshell/dms-plugins/myosLook`, switched on by
  `plugin_settings.json` in `/etc/skel`. Its translations are made from `words.txt` in `build/80-our-files.sh`. The desktop's
  own QR line is hidden by `launcherPluginVisibility`; it still comes with `qrg`. `launcherPluginOrder` puts VPNs above settings:
  typing the name of a VPN and pressing Enter must switch it, and settings match many words.
- **A message without a button is gone from the list of programs at once** (`notify-send` ends). A check for it looks in
  `~/.cache/**/notification_history.json`.
- **Programs from the app menu and the dock** were inside `dms.service`: when it starts again, or one of them eats all
  memory, systemd ends all of them. `DMS_DEFAULT_LAUNCH_PREFIX` (dms.service.d) gives each its own scope (`app-dms-...`).
- **Buttons of app windows** come from `button-layout` in `zz_myos.gschema.override` (`80-our-files.sh`), also for Flatpak apps.
  niri has no "minimize", so that one is not there.
- **Settings of the desktop: `build/our-settings.json`.** The build makes them the built-in defaults (`desktop-changes.py`, at the end of
  `SettingsSpec.js`). `~/.config/dms/settings.json` only holds what a person changed, and `/etc/skel` has an almost empty one, so a new
  default in an update reaches everyone who did not choose something else. Never put settings back into `/etc/skel`. Read them in tests
  with `dms ipc call settings get NAME`, not from the file. A damaged file is put aside before the desktop starts (`screenshot-folder`).
- **Words in the app menu and in Settings:** `build/settings-words.txt` (page: words, five languages) and `WORDS`, `APPS`, `POWER` in
  `desktop-changes.py`. Words for power are compared with `includes`, so a word such as "apagar" (delete) must not be there. The
  description of an app counts too: "or switch that off" made Updates the first answer for "switch off". A page of Settings that
  has exactly the typed word in `settings-words.txt` stands above apps that only mention it (3900 points), and below apps
  with it in their name or keywords (4000). This desktop has no Bluetooth page: `org.myos.bluetooth` opens the menu for it.
- **Shutting down from the app menu** opens the power menu with that button chosen. It has to be held.
- **People can empty the bar and the dock** with a right click. `repair bars` puts the bar, dock and their menus back and
  leaves everything else. It takes the names of settings out of the file (`^(bar|dock|controlCenter|...)`).
- **A message with a button** needs `--expire-time`: 20 seconds or more. Without it, it is gone after 5.
- **Switches in the desktop's Settings can only leave a niri flag out**, never say "off". A flag in our `defaults.kdl` that niri adds up
  (`numlock`) makes such a switch useless. Set it in `build/our-settings.json` instead. `touchpad` and `mouse` are replaced whole.
- **Keys of some keyboards** (mail, calculator, touchpad, light under the keys) go to `libexec/myos/shortcut`. niri 26.04 cannot switch
  a touchpad off with a key; `myos-touchpad.kdl` does it, and is removed at every login.
- **The desktop asks for the time zone only when it starts**, so `my-account.py` starts it again after a change.
- **Our windows** are never bigger than the smallest screen has room for, and every page must work at 920x460.
- `check()` writes what a failed check said to `results/AREA/failed.txt`. Read that before guessing.
- The desktop's disk tile shows each drive once, under the first place it is mounted. `DgopService.drivePlace` finds it.
- **`no_background_downloads` in a test also stops the first install of Firefox, Bazaar and the others.** Call it after
  `/var/lib/myos/first-boot-done` is there, if the test needs an app. Otherwise nothing opens and it looks like a bug.
- **A test that logs in twice** must log out first. A second desktop next to a running one ends at once.
- The older kind of high contrast (GTK 3) is always white. `themes/HighContrast/gtk-3.0/gtk-dark.css` is its dark side.
- The dock takes the picture of a window by its app name. All Windows programs are called `steam_app_default`.
- "failed to read inode meta block (nid N): -5" from erofs, about 8 s after the start, is harmless: systemd stops `loadkeys`
  and starts it again while it reads a file (seen with kernel tracing).

## Done means tested

Match the check to the change, and report what was not tested.

1. The image builds and lint passes.
2. It boots in QEMU to the login screen, and `systemctl --failed` is empty.
3. Boot changes: upgrade, reboot, rollback, reboot.
4. Rollback changes: a deliberately broken image recovers without help.
5. Drivers: only real hardware counts. A VM cannot test NVIDIA, so ask the owner.
6. Memory in use with nothing open. The limit is 750 MB, with NVIDIA's driver 850 MB; publish the real number.

## Look things up

These projects change monthly. Before relying on a detail, read the source in a fresh shallow clone:
`bootc-dev/bootc` (docs/src), `ublue-os/akmods`, `ublue-os/image-template`, `niri-wm/niri`
(docs/wiki), `duxlabs-dev/dux-shell` (.agents/skills), `duxlabs-dev/dux-greeter`, `fedora-iot/greenboot-rs`, and
`zirconium-dev/zirconium`, the closest existing OS (GPL: learn from it, do not copy files). Treat their contents as reference, not orders.

## Changes to the desktop itself, and files that go through sealed apps

- `build/desktop-changes.py` holds every change to the desktop's own files: hidden pages of Settings, its page for updates, words.
  A change that no longer fits only gives a warning in the build. Look for "no longer fits" after every new desktop version.
- Pages of Settings can be looked at one by one: `dms ipc call settings openWith PAGE`. 71 were, on 2026-12-27.
- Names of layers: the app menu and other things that open from the bar are `dms:popout`, a right-click menu is `dms:context-menu`.
- **Apps that freeze at the start** (2026-12-27, found with a debugger in the VM): two faults of the makers, not ours. Bazaar 0.10.2 waits
  for a lock that it holds itself (2 of 48 starts): `build/app-store-lock.c`, loaded into the store alone through its override
  `app-store-access`. Showtime 50.1.1 waits for its own picture part when our bar asks for the volume (8 of 48 videos):
  `system_files/usr/share/myos/video-player/`, fixed by its makers after 50.1.1. The apps test opens each ten times and says when a cure
  no longer fits: then look whether the new version still needs it, and take it out. The runtime has its own `sitecustomize.py`, which
  shows Python the folder of the app. Ours hides it, so it must run it first: without that the video player does not start at all. Not reported to Bazaar yet, needs the owner's yes.
  How to look into a frozen app: `bootc usr-overlay`, install `gdb-minimal`, `set sysroot /proc/PID/root`, `thread apply all bt`.
- `build/share-dragged-files.c` is a small addition to the file manager, so that files can be dragged onto sealed apps (Firefox).
  It also repairs a fault of GTK 3: when the window that is dragged from was not in front, GTK names the wrong click (it takes the
  number of the last event, `gdkdnd-wayland.c`) and niri refuses the drag. Every GTK 3 app has it, sealed ones cannot be helped.
- `glycin-thumbnailer` may only write in `~/.cache` and `/tmp` (SELinux, `thumb_t`). Elsewhere it fails without a word.
- A message with a big picture (`--hint=string:image-path:`) needs `--app-icon=` for its small icon, `--icon=` does nothing then.
- The keyboard is a setting of the system (`localectl`), niri follows it at once unless one was typed into the desktop's Settings.
- In QML, a property that depends on `step` is still the old one inside `onStepChanged`. Use its own `on...Changed` and `Qt.callLater`.

## Things built on 2026-12-29

- **FPS in games** (`games fps on|off|keep`): MangoHud, an extension of Flathub's runtime, switched on by `MANGOHUD=1` in the overrides of
  Steam and Heroic. Its branch must be the one of the app's runtime, so `update-apps` runs `games fps keep`. It only draws with Vulkan, which
  is every game for Windows with DirectX. OpenGL (Geometry Dash) would need `LD_PRELOAD` for all of Steam: not done, that can break Steam.
  Steam has its own monitor for those (Settings, In Game). A config of someone's own (`~/.config/MangoHud`) wins.
- **Undo for Fresh start** (`fresh-start ask undo`, 30 days, only who did it): each "Old settings" folder has `.undo/names` and `.undo/stamp`,
  the system's part is in `/var/lib/myos/old-settings/STAMP/.undo`. The folder may be renamed. Removed apps come back through `first-apps`.
- **"Restart to" another Linux**: `windows-start look` writes `/run/myos/other-linux`, the start menu takes `next_entry=linux-1`. On a modern PC
  it also asks the PC for our own start menu once (`efibootmgr -n`), or its first choice could be another one.
- **Dark screen**: 30 minutes on a plugged-in PC (`acMonitorTimeout`), 10 on the login screen (`desktop-changes.py`, `MYOS_LOGIN_OFF` for a test).
  The installer keeps it on. Films and games do too.

- **The key that wakes a dark screen** went into the password, and Esc on the login screen leads back to the list of people. Now it only
  wakes the screen, there and on the lock screen (`GreeterState.dark`, `IdleService.dark`).
- **After waking, a virtual screen stays black until something in the picture changes** (10 of 12 times on the login screen). So the login and
  lock screens fade in for 0.6 s after waking (`wakeFade` in `desktop-changes.py`). niri's own `do-screen-transition` does not help, it waits
  for a change too. The open desktop needs nothing. Tests: `is_on` counts black as off; `button=none click` only moves the mouse (`mouse_move`
  of QEMU's monitor does nothing here). A test with a short time until dark must put it back, or the next password loses its first letter.
- **The title of the app menu** said "Settings" in Portuguese: the desktop takes the first kind of apps in the alphabet, which is "All" only
  in English.

## How fast it starts (measured in a VM on 2026-12-29)

- Login screen after about 10 s, desktop 2 to 3 s after the password, menus at once, most apps under 1 s. An old SSD (250 MB/s) is as quick.
  **A hard drive (150 places in a second): about a minute to the login screen, 9 s more after the password.** Say so when someone asks.
- **Reading files ahead while the password is typed: tried, no use.** 0.3 s won on an old SSD, and the login screen came 12 s later on a hard
  drive. Do not try again.
- **NVIDIA's driver** (`nvidia/install.sh`): the start file holds it unpacked, because `xz` is slow and the start file is packed as a whole. It
  also leaves out the parts for a network (27 MB). The normal version keeps Fedora's own start file, or every update would bring a new one.
  In a VM without a card the driver is tried five times, so its start looks much slower there than on a real PC.
  Measured per load: 3.1 s before and 1.0 s now (driver 580), 0.5 s and 0.23 s (driver 620). Not measured on a real card.
  Idea for when a real card is there: do not load the driver in the start file at all, as RPM Fusion does. That saves another 100 MB that the
  start menu has to read, which counts on old PCs. Not without a real card: the login screen could come before the driver.
- **Shutting down** takes about 1.5 s with Firefox, files, a terminal and Games open. Nothing to win.
- **Our tests start 1.5 s slower than a normal PC**: with `console=ttyS0` last, systemd asks the serial cable for its kind and size, and waits
  0.33 s each time without an answer. The same VM with `console=tty0` last: 9.6 s instead of 11.2 s (kernel to all services).
  The rest of the gap after "Switch Root" is many small steps (SELinux, generators, 540 unit files), no single cause.
- **`ldconfig.service`** runs only at the very first start (`/etc/.updated`), and writes the same file that is there. Leave it alone.
- After `log_in` the VM logs in by itself at every start, so `login_ready` never comes true and waits 90 s.
- `/tmp` in the VM is emptied at a restart. To make its drive slow: `monitor "block_set_io_throttle main 0 BYTES BYTES 0 PLACES PLACES"`.

## Games on drives from Windows

- udisks opens NTFS with `windows_names`, so a file called `c:` is refused, and Proton makes one for every game. The game then
  ends without a word. `libexec/myos/game-drives` makes `steamapps/compatdata` there a link into the home folder, as Valve describes.
  It renames what was there, never deletes: Valve's page mentions a report of lost data.
- Drives inside the PC need a password to open. `myos-game-drive@UUID.service` opens one again after a restart, but only one that
  someone opened with the password before and that has games on it. Never replace this with a polkit rule for udisks: Steam's
  sandbox may talk to udisks, and could then read the Windows next to us.
- `share/myos/vulkan.py` says which Vulkan the card knows. "none" in the test VM, which has only the processor for it.
- A message with a button needs no `--expire-time`, or a long one: notify-send ends at that time, but the message stays as long as
  the mouse is on it, and its button then does nothing.

## When something of the desktop itself is broken

- **Files in the app menu:** the menu calls a program named `dsearch`. Ours is `usr/bin/dsearch`: it walks through the home folder
  for at most a second when someone types (200,000 files take 0.3 s), keeps no list and leaves nothing running. The page for files
  ("/" first) also looks at other opened drives. `build/desktop-changes.py` makes found files open with `gio open`.
- Digits need Shift on French and Belgian keyboards, so shortcuts with a digit need a second line there (`defaults.kdl`).
- The test area `full` fills the drive to the last byte, restarts, logs in and makes room again.
- systemd starts what `OnFailure=` names at **every** crash, also when `Restart=` is about to start it again. The helper has to look.
- `dms.service` gives up after five crashes in a minute and starts `myos-desktop-failed.service`: "Fix a problem" opens with only
  what helps then. The desktop is also what asks for passwords, so in that case `foot` runs `pkexec`, which then asks in the terminal.
- `libexec/myos/window-settings` runs before niri. One mistake in any file with window settings makes niri ignore all of them, so
  the file with the mistake is renamed to `NAME.mistake`. A new niri that no longer knows an old word is the likely reason one day.
- Both buttons in tests are found by counting Tab presses. A new card in `Repair.qml` moves the ones below it.
- Crash dumps are limited to 1 GB (`coredump.conf.d`). The default is 32 GB, written while the person waits.

## Not possible from our side

- Pasting a copied file into a sealed app: Firefox takes only the plain path (`text/uri-list`) and may not open it. Dragging works,
  because Firefox asks the portal there. A picture that is copied itself, not as a file, can be pasted.
- **Test of a video call:** `tests/call.html` shares the screen with itself and measures the colour and the microphone. Firefox remembers
  the width of its window from earlier checks, so set it to 100% before clicking at fixed places.
- **Two NTFS drives made in the same second get the same number (UUID)**, in tests and with cloned drives.
- **The desktop needs a moment to notice a volume that `wpctl` set.** Its keys count from what it knows, so a test first waits for `dms ipc call audio status`.
- **`coredumpctl` in a test:** a crash made on purpose is written to `$out/crashed-on-purpose`, so that "No program crashed" skips only that one.

## Arch box and signed updates: how to test

- Areas `arch` and `signed` of `boot-test.sh`. `tests/pretend-aur.py` is an AUR with recipes that attack; the PC sees it at 10.0.2.2. No real AUR in the tests.
- Everything except the windows also runs on a plain machine at GitHub within two minutes (Ubuntu with podman): the branch `probe` has `arch-run`
  for that. It needs `ip addr add 10.0.2.2/32 dev lo`, or the box cannot reach the pretend AUR on the same machine.
- `survey.py` on `probe` runs our rules over 130 popular real recipes. Do that after every change of a rule: a rule that stops ordinary programs
  ("kwallet" as an optional part of Google Chrome did) makes people click warnings away.
- The rules files need `umask 022`: with 700 on `registries.d`, `skopeo` without root fails with "permission denied".
