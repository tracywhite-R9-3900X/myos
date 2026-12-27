---
name: os-security
description: Security rules for our OS. Use when adding a package, repo or base image, writing CI or signing steps, designing the package tiers or community-app sandbox, handling keys, Flatpak permissions or Windows .exe files, and before any public release.
---

# OS security

Promise to users: installing an app cannot quietly steal their logins or take over the PC.
Isolation carries that promise. Scanning only helps.

## Why isolation comes first

In June 2026 attackers adopted orphaned AUR packages and edited their build scripts to pull in a
malicious package named `atomic-lockfile`, delivering a credential stealer and an eBPF rootkit.
A dependency install looks normal, so a scan for base64 or `curl | bash` can miss it.

## Tiers

| Tier | What | Rule |
|---|---|---|
| 1 | The OS image | Signature checked before staging. Only the updater touches it |
| 2 | Verified Flathub apps | Default for search and install. Permissions shown in plain words |
| 3 | AUR and community code | Separate `lab` command, always in a container, never on the host |

Search never shows Tier 3 results. Names match a signed allowlist exactly; a near match stops
and asks. Never auto-correct a name into an install.

## Tier 3 pipeline

1. **Freeze:** block on a maintainer change, an orphan adoption, or a version under 14 days old.
2. **Scan:** new URLs, new npm/pip/cargo dependencies, install hooks, obfuscation, secret paths.
3. **Fetch:** network on, nothing private mounted, checksums enforced.
4. **Build:** rootless Podman, empty home, `--network=none`, `--cap-drop=all`,
   `--security-opt=no-new-privileges`.
5. **Run:** still contained. A clean build can produce a malicious program.

A passing scan means "nothing known was found". Never show the word "safe".

## Checker for downloaded programs (built 2026-12-27)

Runs when a program is opened, never in the background. Known malware: block, say why, "open anyway" after two more
clicks. Odd: warn. The list is downloaded and compared on the PC; no file, name or fingerprint is ever sent. The sealed
box stays the real protection: a file that passes still gets no access to the user's files.

- `share/myos/malware.py`, called by `myos-run-exe` before a box is made. It runs `yara` in its own box without internet.
- The list: YARA Forge, core rules, from GitHub. Every rule names its licence; rules without one are left out. DRL 1.1
  wants the author's name next to a match, so the window shows it. A new list replaces the old one only when it finds
  nothing in our own system. The signature of the download is only HTTPS: whoever controls that GitHub project can make
  the checker miss things or cry wolf, but cannot run code with it.
- Not used: ClamAV (1 GB of memory or more), MalwareBazaar (a personal key for every download).
- Only Windows programs are checked. AppImages do not open at all here; when that changes, check them first.
- It finds what others have found before. Say "Nothing known was found", never more.

## Things that look like sandboxes and are not

- **Distrobox / Toolbx:** share the real home folder by default.
- **Wine / Proton:** `Z:` exposes the filesystem. `myos-run-exe` gives each program a private home and
  hides the session bus, which could start programs outside the box. Never pass the bus through.
  Known gap: programs share one X11 display and the network.
- **Flatpak with `home` or `host` access:** can read nearly everything. Block `~/.ssh`,
  `~/.gnupg` and browser profiles by default, and test that the block works.
- **X11:** apps can watch each other's input. Prefer Wayland.
- **Drives inside the PC:** Steam's Flatpak may talk to UDisks2, the service that opens drives. A rule that opens all drives without a
  password would let every game read the Windows next to us. Only a drive with games that the owner opened with the password once is
  opened again (`game-drive`), and never when two drives have the same number.

## We are the supply chain

- Pin GitHub Actions by full commit hash and base images by digest. Let Renovate propose updates.
- Give each CI job the least permission it needs. Never expose signing secrets to pull requests.
- Sign images with cosign. Installed systems must refuse unsigned ones.
- Keep an offline backup of the signing key, and plan rotation with an overlap where old and new
  keys both work. A PC that was off for months must still update.
- GitHub needs two-factor login, preferably a hardware key.
- Prefer Fedora packages. A COPR or third-party repo is one more party that can run code as root
  on every user's PC: name the owner and the reason before adding it.
- Never commit or print keys. Never enrol the public TEST keys in `ublue-os/akmods` (certs/test).

## Prove it

Before claiming protection works, run the attack harmlessly: plant a fake `~/.ssh/id_test` and a
fake browser profile, have a test package try to read and send them, and confirm it fails at build
time AND at run time. Also confirm an unsigned image is refused.

## Before a public release

Updates clean for about two months, rollback proven on real hardware, both test PCs passing, key
backup tested, a way to report problems, an original name and logo (Fedora's are trademarks), and
NVIDIA redistribution terms checked.
