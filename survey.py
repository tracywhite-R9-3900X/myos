"""How many popular recipes do our rules refuse, and why? Only reads them."""
import collections
import concurrent.futures as C
import json
import pathlib
import subprocess
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, "system_files/usr/share/myos")
import arch_rules as R  # noqa: E402

names = """yay yay-bin paru paru-bin google-chrome google-chrome-beta visual-studio-code-bin spotify spotify-adblock discord-canary discord_arch_electron vesktop-bin webcord-bin
slack-desktop zoom teams-for-linux-bin microsoft-edge-stable-bin brave-bin librewolf-bin zen-browser-bin vivaldi floorp-bin opera ungoogled-chromium-bin 1password 1password-cli
bitwarden-bin protonvpn-gui mullvad-vpn-bin nordvpn-bin expressvpn cloudflare-warp-bin tailscale-git anydesk-bin teamviewer rustdesk-bin parsec-bin sunshine-bin moonlight-qt-bin
minecraft-launcher prismlauncher-qt5-bin heroic-games-launcher-bin lutris-git protonup-qt proton-ge-custom-bin bottles r2modman-bin mangohud-git goverlay-git gamescope-git
an-anime-game-launcher-bin osu-lazer-bin ryujinx-bin rpcs3-bin pcsx2-latest-bin dolphin-emu-git yuzu-mainline-bin steamcmd sublime-text-4 jetbrains-toolbox
intellij-idea-ultimate-edition pycharm-professional android-studio postman-bin insomnia-bin cursor-bin claude-code zed-git github-desktop-bin gitkraken lazydocker-bin nvm rbenv
pyenv-virtualenv miniconda3 conda flutter-bin ttf-ms-fonts ttf-ms-win11-auto apple-fonts bibata-cursor-theme-bin whitesur-icon-theme-git papirus-folders pfetch neofetch cava
cmatrix-git pipes.sh ani-cli-git spicetify-cli stremio notion-app-electron obsidian-bin typora anki-bin zotero-bin onlyoffice-bin wps-office masterpdfeditor davinci-resolve makemkv
hypnotix freetube-bin youtube-music-bin tidal-hifi-bin plexamp-appimage wlogout swaylock-effects-git hyprshot waypaper swww-git grimblast-git eww-git waybar-git walker-bin
auto-cpufreq optimus-manager envycontrol nvidia-470xx-dkms timeshift-autosnap downgrade pamac-aur octopi snapd ventoy-bin balena-etcher mongodb-bin ngrok quickemu ferdium-bin
telegram-desktop-bin beeper-v4-bin localsend-bin syncthingtray opentabletdriver logiops openrazer-driver-dkms ckb-next""".split()


def info(some):
    url = "https://aur.archlinux.org/rpc/v5/info?" + urllib.parse.urlencode([("arg[]", n) for n in some])
    return {r["Name"]: r for r in json.load(urllib.request.urlopen(url, timeout=60))["results"]}


known = {}
for i in range(0, len(names), 50):
    known.update(info(names[i:i + 50]))
print(len(names), "names,", len(known), "exist")
now = time.time()


def one(n):
    i, d = known[n], pathlib.Path("/tmp/survey") / n
    if subprocess.run(["git", "clone", "-q", f"https://aur.archlinux.org/{i['PackageBase']}.git", str(d)], capture_output=True, timeout=120).returncode:
        return n, None

    def git(*a):
        return subprocess.run(["git", "-C", str(d), *a], capture_output=True, text=True, errors="replace").stdout

    rows = [line.split("\t") for line in git("log", "--format=%H%x09%at%x09%ct%x09%an").splitlines() if line.count("\t") == 3]
    history = [{"id": a, "when": max(int(b), int(c)), "who": w.strip().lower()} for a, b, c, w in rows]
    history[0]["when"] = max(history[0]["when"], i["LastModified"])
    chosen = R.choose(history, now)
    if not chosen:
        return n, [("stop", "too-new")]
    git("checkout", "-q", chosen["id"])
    files = {}
    for p in d.rglob("*"):
        name = str(p.relative_to(d))
        if p.is_file() and not p.is_symlink() and not name.startswith(".git/") and name != ".SRCINFO":
            data = p.read_bytes()[:1000000]
            if b"\0" not in data:
                files[name] = data.decode("utf-8", "replace")
    src = R.recipe((d / ".SRCINFO").read_text(errors="replace"))
    return n, R.about_people(i, history, now, None) + R.about_recipe(src, files, None)


def careful(n):
    try:
        return one(n)
    except Exception as e:
        return n, [("stop", "survey broke", repr(e)[:200])]


count, why = collections.Counter(), collections.Counter()
with C.ThreadPoolExecutor(6) as pool:
    for n, found in pool.map(careful, [n for n in names if n in known]):
        verdict = "failed" if found is None else R.worst(found)
        count[verdict] += 1
        why.update({x[1] for x in found or [] if x[0] == "stop"})
        print(f"{verdict:8} {n:34}", [x for x in found or [] if x[0] == "stop"] or [x[1] for x in found or []])
print(count, why)
