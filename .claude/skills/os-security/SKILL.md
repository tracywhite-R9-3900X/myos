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

## Signed updates (built 2026-12-28)

- PCs follow `/etc/containers/policy.json`: for our image only versions signed with a key in `share/myos/keys/*.pub`, everything else as before.
  bootc uses it too, also on PCs that were installed before. `signing/trust.sh` writes it during the build. **No `*.pub` there: no rule, and nothing
  is signed.** So the keys come first, then a full build.
- Two keys, made by the owner in a browser page (`signing/make-keys.html`, nothing leaves it). "Current" is the GitHub secret `SIGNING_KEY`.
  "Backup" is only on the owner's USB stick. Never ask for either in the chat. Claude gets only the open halves.
- Signing is a job of its own (`publish`) on a machine that ran none of the build. It uploads under a dated name, signs that exact version, checks it with
  the rules PCs have, and only then moves `latest`, `nvidia`, `nvidia-lts`. No `cosign`: podman's own signing, with `wrap-key.py` for the format of the key.
- **Current key lost or stolen:** put the backup key in as `SIGNING_KEY`, make two new ones, add their open halves, build. PCs that were off for months know
  the backup key, so they still take it. Never take a key out of `keys/` in the same version that is the first signed with another one.
- Known gap: someone who controls the server can offer an older version that we did sign. PCs do not compare dates.
- **Proven with the real server and the real key (2026-12-28, in a VM):** a new PC takes signed `latest` and refuses unsigned versions, by name and by
  number. A PC with the last unsigned version (008a03c) takes the signed one, gets rule and keys with it, and refuses unsigned ones from then on.
  bootc does not ask the server for a version that is already on the PC (`bootc switch NAME@sha256:...`), so nothing is checked then: not a hole, but
  a test needs a version that the PC has never seen.
- `tests/check-signing.sh` proves it with a pretend server (stranger's key, none, moved name, backup). The test area `signed` does it on a running PC.
- `keyPaths` (several keys) needs a newer podman than GitHub's machines have. There, try one key after the other.
- The keys were made by the owner on 2026-12-28 (`make-keys.html`). `sign.sh` refuses to sign with the backup key: it was pasted into GitHub by mistake once.
  When the first key is really lost or stolen: add `BACKUP_KEY: yes` next to `SIGNING_KEY` in both workflows, and in the same version swap the lost `.pub` for a new one.
- The secret on GitHub may be called `SIGNING_KEY` or `SIGNIN_KEY` (the owner's spelling). A secret that is missing shows up as nothing in the log, one that is there as `***`.

## Arch box (built 2026-12-28): programs from the AUR

`share/myos/arch-box.py` does it, `arch_rules.py` judges the recipes, `sealed_door.py` gives a window without powers, `arch/` is the small Arch. Window: `Arch.qml`.
Each program has an image and an empty home of its own.
- **14 days:** takes the newest version that is at least that old, or popular programs that change weekly could never be installed. Dates and names inside a
  recipe can be made up, so for the newest one the AUR's own clock counts. Older ones can still lie about who made them.
- Stops: nobody looks after it, someone new took over, reaches for keys, hides something, runs something straight from the internet, and after an update
  a new source such as npm. Asks: few votes, unchecked files, newest code. A clever thief gets past all that (`box-good` in the tests does), so the box has to hold.
- Building has no internet. Many recipes that want npm or cargo at that moment fail, on purpose.
- The menu entry is ours: only the checked name and a number are in its command. Icons are drawn again by glycin.
- **Sound was a way out:** the sound service loads modules on request, and one kind (LADSPA) is a file with code that then runs outside every box. A program
  could put such a file into its shared folder. So `sealed_door.py` passes on only the commands for playing and recording, and
  `pipewire-pulse.conf.d/60-myos.conf` forbids modules for everyone, because Windows programs have the plain sound socket. Known gap: a program that
  may record can also record what other programs play.
- **`selinux/myos-box.cil` is our only own SELinux rule** (`map write` on `user_tmp_t`, never `open`). The desktop hands every window two files in memory, open for
  writing: picture formats and the keyboard layout. Without the rule they get lost on the way and no window opens. Every program may already read what it is handed.
  The test puts a file of the user into a box on purpose and checks that it stays closed.
- **`bwrap` inside a box** is ours (`arch/bwrap`, first in the PATH): it gives the inner lock a `/dev` without a terminal, because SELinux refuses
  `container_t` a `devpts` of its own. Without it GTK reads no picture and Spotify crashes. It is there so that programs run, not to protect: a
  program in the box can go around it, and wins nothing by that. Do not solve it with an SELinux rule. Chrome and VS Code lock up their own pages without it.
- **An AUR program that needs other AUR programs:** `in_order` builds the needed ones first, and what those need from Arch is fetched before the
  part without internet. Recipes that download while they build (Go programs such as yay) fail on purpose.
- **A box ends by itself** when it has no window and hardly works for half a minute (`end_when_hidden`; two minutes if no window was ever seen). Discord and
  others hide in the bar, and from a box they cannot get there. Windows are counted by asking niri and comparing the group (cgroup) of each window's program.
- **A program that does not open in a box** mostly lacks a library that every normal Arch desktop has. Then it goes into `arch/Containerfile`. For programs with
  a Qt of their own, `QT_DEBUG_PLUGINS=1` names it. Opened in the VM on 2026-12-28: Spotify, Discord, Vesktop, Heroic, Minecraft's launcher, ONLYOFFICE, Zoom,
  Slack, Brave, Chrome, VS Code, Sublime Text, ProtonUp-Qt. Nobody logged in to any of them.
- SELinux: programs in a box are `container_t` and may only talk to sockets with that label. `listen()` gives it to ours. Taking the label back needs a
  real write of nothing (`os.write(f, b"")`); Python's `f.write("")` does not write at all.
- Wayland only through `wp_security_context`: no pictures of the screen, no typing, no reading of what was copied. Without it the program does not open.
- What a program in there can still do: use the internet, sound and the microphone, use the processor, and show a window that lies.
- NVIDIA's driver is not in the box, so there programs draw slowly. AMD and Intel are quick.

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
