# OS project glossary

## The big idea
**Image:** the whole OS packed as one file. Everyone gets the same tested one.
**Atomic update:** the new version is prepared on the side, then swapped in at restart. It fully
works or doesn't happen.
**Rollback:** starting the previous version of the OS. Your files are not changed or restored.
**bootc:** the tool that installs and swaps images.
**Fedora:** the Linux project whose tested parts we build on.
**Containerfile:** our recipe. It lists what goes into the image.

## Starting up
**BIOS / UEFI:** the built-in software that starts a PC. BIOS is the old kind.
**Bootloader (GRUB):** the small program that starts the OS.
**Kernel:** the core of the OS that talks to the hardware.
**Initramfs:** a mini-system that loads first and starts the real one.
**Driver:** what lets the kernel use a piece of hardware.
**Secure Boot:** the PC only starts software signed by someone it trusts.
**Greenboot:** checks that a new version started properly, and goes back if it didn't.

## The desktop
**Wayland:** the modern way Linux draws windows.
**Compositor / window manager (niri):** places windows on screen.
**Tiling:** windows are arranged for you. **Floating:** you drag them around, like Windows.
**Shell (Dux Modular Shell):** the bar, app launcher, notifications and lock screen.

## Apps
**Flatpak / Flathub:** apps in their own box / the store they come from.
**Wine / Proton:** run Windows apps on Linux. Proton is Valve's version for games.
**Prefix:** a pretend Windows drive. We give each app its own.
**AUR:** Arch's community app collection. Anyone can post there, so we isolate it.
**Sandbox / container:** a box that limits what a program can see.

## Building it
**Repository (repo):** the project's folder on GitHub, with its full history.
**Commit:** one saved change in that history.
**CI:** GitHub's computers building and testing every change.
**Signing key:** proves an update came from us. If it's stolen, attackers can fake updates.
**VM:** a pretend PC inside a real one. Safe to break.
**ISO:** the file you put on a USB stick to install the OS.
