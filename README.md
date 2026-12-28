# Nocturne (working name)

A Linux desktop that is hard to break: every PC runs the same tested version, updates swap in whole,
and you can always go back. Built on Fedora, with the niri desktop and support for Windows apps.

**Status: early alpha. Virtual machines only. Do not install it on a PC you need.**

## What happens on every change

GitHub builds the OS, starts it in a virtual machine, and checks the login screen, desktop, a Windows
program, updates that install themselves, and going back by itself after a bad one. It is published only if everything passes. Open the **Actions** tab
to see results and screenshots.

## What is in here

| Folder | What it is |
|---|---|
| `packages/fedora.txt` | Every package we include, and why |
| `build/` | The steps that turn Fedora into our OS |
| `system_files/` | Our settings and small tools, laid out as they appear on the PC |
| `nvidia/` | The two versions with NVIDIA's own driver |
| `live/` | The download for a USB stick: try it, make room next to another system, install |
| `tests/` | The automatic virtual machine test |
| `.github/workflows/` | Tells GitHub when to build and test |
| `.claude/skills/` | The project's rules, for Claude |

## Shortcuts

Everything also works with the mouse.

| Keys | Does |
|---|---|
| Windows key | Find and open anything |
| Windows key + F1 | Show all shortcuts |
| Windows key + E / I | Files / Settings |
| Windows key + D | Show the desktop |
| Windows key + Tab | See all windows |
| Windows key + Left / Right | Move between windows |
| Windows key + V / . | What you copied / Emoji |
| Print Screen, or Windows key + Shift + S | Screenshot |
| Windows key + L | Lock |
| Alt + F4 | Close window |
| Ctrl + Alt + Delete | Fix a problem |

## Trying it in a virtual machine

1. Sign in to GitHub and download [the ISO of 28 December 2026](https://github.com/tracywhite-R9-3900X/myos/actions/runs/52250692857/artifacts/18031687564)
   (4 GB, there until 11 January 2027). Leave it in the Downloads folder. It can stay a zip file.
2. On a Linux PC with QEMU, run:

```bash
bash -c 'curl -fsSL https://raw.githubusercontent.com/tracywhite-R9-3900X/myos/main/live/vm.sh -o /tmp/vm.sh && bash /tmp/vm.sh "$@"' vm
```

It changes nothing on that PC. It needs 25 GB of drive space and 5 GB of free memory.

## Not proven yet

Everything above is tested in virtual machines only. On real PCs, nobody has checked these yet:

- NVIDIA's driver with a real card, and Secure Boot with it
- Installing next to a real Windows or another real Linux
- Updates, and going back by themselves
- Sleep, battery, printers, controllers and games

## Not done yet

- Signed updates: built, waiting for the keys (`signing/`)
- The box for programs from the AUR: built, being tested
- A name, a logo and a license
