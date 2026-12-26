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
| `tests/` | The automatic virtual machine test |
| `.github/workflows/` | Tells GitHub when to build and test |
| `.claude/skills/` | The project's rules, for Claude |

## Shortcuts

`Super` is the Windows key.

| Keys | Does |
|---|---|
| Super + Space | Open an app |
| Super + E / Super + I | Files / Settings |
| Super + Tab | See all windows |
| Super + Left / Right | Move between windows |
| Super + Shift + S | Screenshot |
| Super + L | Lock |
| Alt + F4 | Close window |
| Super + F1 | Show all shortcuts |

## Not done yet

- NVIDIA drivers on real PCs (built, tested only without a card)
- Updates and going back by themselves on real PCs (tested only in virtual machines)
- Signed updates, community-app sandbox (Phase 2)
- Friendly installer, Secure Boot with NVIDIA (Phase 3)
- A name, a logo and a license
