#!/usr/bin/python3 -I
"""Programs from the AUR, Arch's collection of recipes that anyone can upload, each in a closed box of its own.

arch-box.py info              what is there and what is going on, as JSON
arch-box.py set-up            make the small Arch that the boxes come from
arch-box.py look NAME         who made it, what does it do, what speaks against it? Installs nothing. As JSON, and remembered for:
arch-box.py add NAME          build exactly what was looked at and give it a box (NAME is one that "look" did not refuse)
arch-box.py open NAME [N]     open it, or its N-th entry in the app menu
arch-box.py remove NAME       throw the box away, with everything the program saved in it
arch-box.py remove-all        all boxes and the small Arch too
arch-box.py work WHAT [NAME]  used by the window: do set-up, look or add as a job of its own, so that the window can be closed
arch-box.py stop              stop that job

What such a program can reach: its own empty home, one shared folder ("Arch files/NAME"), the internet, windows, sound. Not the files, logins
or other programs of this PC, and not the other boxes. It is built the same way: what is needed gets fetched first, with nothing private
around, and then it is built without any connection. See arch_rules.py for what is refused before that.
"""
import fcntl
import hashlib
import json
import os
import re
import shlex
import shutil
import signal
import socket
import stat
import subprocess
import sys
import threading
import time
import unicodedata
import urllib.parse
import urllib.request
from pathlib import Path

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import arch_rules as rules  # noqa: E402

HOME = Path(os.path.expanduser("~"))
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "myos/arch"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "myos/arch"
MENU = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "applications"
AUR = os.environ.get("MYOS_AUR", "https://aur.archlinux.org").rstrip("/")  # the tests have their own
BASE = "localhost/myos-arch/base"
BUILD = "localhost/myos-arch/build:now"
STATE = DATA / "now.json"
JOB = "myos-arch-work.service"
STEPS = {"set-up": 1, "read": 2, "get": 3, "build": 4, "check": 5, "box": 6}
SEALED = ["--cap-drop=all", "--security-opt=no-new-privileges", "--userns=keep-id:uid=1000,gid=1000", "--user=1000:1000", "--hostname=arch-box", "--pids-limit=8192", "--log-driver=none"]


class Stop(Exception):
    """Does not go on. The words are for the person: one of ours (see words.txt), and what goes in %1."""


def words(*parts):
    """Our texts in the language of the desktop."""
    try:
        said = subprocess.run(["/usr/libexec/myos/words", *parts], capture_output=True, text=True, timeout=30, check=False).stdout.strip()
    except OSError:
        said = ""
    return said or parts[0]


def log(*parts):
    print(*parts, file=sys.stderr, flush=True)


def podman(*args, check=True, capture=True, time_limit=7200, give=None, quiet=False):
    if not quiet:
        log("+ podman", " ".join(shlex.quote(str(a)) for a in args)[:600])
    done = subprocess.run(["podman", *map(str, args)], input=give, stdout=subprocess.PIPE if capture else sys.stderr, stderr=subprocess.PIPE if capture else None,
                          text=True, errors="replace", timeout=time_limit, check=False)
    if capture and done.returncode:
        log(done.stdout[-3000:], done.stderr[-3000:])
    if check and done.returncode:
        raise subprocess.CalledProcessError(done.returncode, "podman", done.stdout, done.stderr)
    return done


def there(image):
    return podman("image", "exists", image, check=False).returncode == 0


def image_of(name):
    # Names of images know fewer signs than names of recipes.
    return "localhost/myos-arch/app-" + re.sub(r"[^a-z0-9]+", "-", name).strip("-") + "-" + hashlib.sha256(name.encode()).hexdigest()[:8]


def box_of(name):
    return "myos-" + image_of(name).rsplit("/", 1)[1]


def label_of(name):
    """A mark of its own for SELinux, so that one box cannot open the files of another. Always the same one: otherwise all files get marked anew each time."""
    number = int(hashlib.sha256(name.encode()).hexdigest(), 16) % (1023 * 512)
    one, two = divmod(number, 1023)
    return f"--security-opt=label=level:s0:c{one},c{one + 1 + two % (1023 - one)}"


def write(place, data):
    place.parent.mkdir(parents=True, exist_ok=True)
    new = place.with_name(place.name + ".new")
    new.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    os.replace(new, place)


def read(place):
    try:
        return json.loads(place.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def now(step=None, name="", **more):
    """For the window: what is being done."""
    write(STATE, {"step": STEPS.get(step, 0), "name": name, "pid": os.getpid(), **more} if step else {"step": 0, "name": name, **more})


def room():
    place = next(p for p in (DATA, *DATA.parents) if p.exists())
    return shutil.disk_usage(place).free


# --- the small Arch ---

def set_up(fresh=False):
    week = time.strftime("%G-%V")
    old = podman("image", "inspect", BASE, "--format", '{{index .Labels "org.myos.arch.week"}}', check=False).stdout.strip()
    if old == week or (old and not fresh):
        return
    now("set-up")
    if not old and room() < 6e9:
        raise Stop("Your drive is too full for this. It needs 6 GB of room.")
    language = re.match(r"[a-z]{2,3}_[A-Z]{2}\.UTF-?8", os.environ.get("LANG", ""), re.I)
    try:
        podman("build", "--pull=missing", "--build-arg", f"WEEK={week}", "--build-arg", "LOCALE=" + (language[0].split(".")[0] + ".UTF-8" if language else "C.UTF-8"),
               "--label", f"org.myos.arch.week={week}", "-t", BASE, "--network=pasta", os.path.join(HERE, "arch"), capture=False)
    except subprocess.CalledProcessError as e:
        if old:  # an older one is good enough
            return
        raise Stop("The download did not work. Check your internet connection and try again.") from e
    podman("image", "prune", "-f", "--filter", "label=org.myos.arch", check=False)


def in_box(folder, script, *args, internet=False, image=BASE, check=True, **more):
    """Runs our own script on things from strangers. It sees this one folder and nothing else of the PC."""
    return podman("run", "--rm", "--init", "--replace", "--name=myos-arch-work", *SEALED, "--network=" + ("pasta" if internet else "none"),
                  "-e", "HOME=/tmp/home", "-e", "LC_ALL=C.UTF-8", "-v", f"{folder}:/work:Z", "-w", "/work", image, "bash", "-euc", "mkdir -p /tmp/home /work/out /work/files; " + script,
                  "_", *args, check=check, **more)


# --- looking at a recipe ---

def ask_aur(names):
    if not names:
        return {}
    question = urllib.parse.urlencode([("arg[]", n) for n in names])
    request = urllib.request.Request(f"{AUR}/rpc/v5/info?{question}", headers={"User-Agent": "myos-arch-box"})
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            found = json.loads(answer.read(5_000_000))
    except (OSError, ValueError) as e:
        raise Stop("The AUR does not answer. Try again later.") from e
    # Only exactly this name. A name that is almost right is how people get tricked.
    return {one["Name"]: one for one in found.get("results", []) if isinstance(one, dict) and one.get("Name") in names}


def files_in(folder):
    """The texts that come with a recipe. Only real files right in it, never what a link points to."""
    out = {}
    for path in sorted(folder.rglob("*")):
        name = str(path.relative_to(folder))
        if name.startswith(".git/") or name == ".SRCINFO":
            continue
        try:
            with open(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as f:
                if stat.S_ISREG(os.fstat(f.fileno()).st_mode) and b"\0" not in (data := f.read(1_000_000)):
                    out[name] = data.decode("utf-8", "replace")
        except OSError:
            continue
    return out


def get_recipe(base, info, before):
    """Fetches one recipe, picks the state that is out for long enough, and says what speaks against it."""
    folder = CACHE / "recipes" / base
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    done = in_box(folder, """git clone -q "$1" recipe; cd recipe; git log --format='%H%x09%at%x09%ct%x09%an'""", f"{AUR}/{base}.git", internet=True, check=False, time_limit=600)
    history = []
    for line in done.stdout.split("\n"):
        if len(part := line.split("\t")) == 4 and re.fullmatch(r"[0-9a-f]{40,64}", part[0]):
            history.append({"id": part[0], "when": max(int(part[1]), int(part[2])), "who": part[3].strip().lower()})
    if done.returncode or not history:
        raise Stop("The AUR does not answer. Try again later.")
    # The dates in there are made by whoever changed it. Only the AUR's own clock cannot be set back: that was the last change.
    history[0]["when"] = max(history[0]["when"], info.get("LastModified") or 0)
    moment = time.time()
    chosen = rules.choose(history, moment)
    if chosen is None:
        days = rules.WAIT - int((moment - history[-1]["when"]) // rules.DAY)
        return {"found": [("stop", "too-new", max(days, 1))], "version": info.get("Version", "?"), "when": history[0]["when"]}
    done = in_box(folder, 'cd recipe; git checkout -q --detach "$1"; makepkg --printsrcinfo', chosen["id"], check=False, time_limit=120)
    srcinfo = rules.recipe(done.stdout)
    if done.returncode or not srcinfo["pkgnames"]:
        return {"found": [("stop", "broken")], "version": info.get("Version", "?"), "when": chosen["when"]}
    files = files_in(folder / "recipe")
    # What was changed after this state does not count against it: this is the one from before that.
    found = rules.about_people(info, history[history.index(chosen):], moment, before) + rules.about_recipe(srcinfo, files, before)
    return {"found": found, "version": srcinfo["version"], "when": chosen["when"], "id": chosen["id"], "srcinfo": srcinfo, "servers": rules.servers(srcinfo),
            "fetchers": rules.fetchers(files), "maintainer": info.get("Maintainer"), "newer": info.get("Version") if history[0]["id"] != chosen["id"] else None}


def not_from_arch(needs):
    """Those that Arch itself does not have."""
    if not needs:
        return []
    done = podman("run", "--rm", *SEALED, "--network=none", BASE, "bash", "-c", 'for one in "$@"; do pacman -Sp --print-format %n -- "$one" >/dev/null 2>&1 || printf "%s\\n" "$one"; done', "_", *needs)
    return [line for line in done.stdout.split("\n") if line in needs]


def look(name):
    """Everything about one program and what it brings along. Gives what the window shows, and keeps what "add" needs."""
    name = name.strip()
    if not rules.NAME.fullmatch(name):
        return {"name": name[:100], "result": "no-name"}
    set_up()
    now("read", name)
    installed = read(DATA / "apps" / name / "info.json") or {}
    first = ask_aur([name]).get(name)
    if first is None:
        if not not_from_arch([name]):
            plan = {"name": name, "result": "nothing", "arch": True, "parts": [], "needs": [name], "found": [], "about": "", "made": int(time.time())}
            write(CACHE / "plans" / f"{name}.json", plan)
            return plan
        return {"name": name, "result": "unknown"}
    parts, waiting, known, needs, found = [], [(name, first)], {}, [], []
    while waiting:
        this, info = waiting.pop(0)
        base = info.get("PackageBase") or this
        if not rules.NAME.fullmatch(base) or len(known) >= 20:
            return {"name": name, "result": "stop", "found": [["stop", "too-many"]]}
        known[this] = base
        same = next((p for p in parts if p["base"] == base), None)
        if same:  # one recipe can make several packages
            same["names"].append(this)
            continue
        part = get_recipe(base, info, installed.get("parts", {}).get(base))
        parts.append({"base": base, "names": [this], **part})
        found += [[*one, "" if this == name else this] for one in part["found"]]
        src = parts[-1].pop("srcinfo", None)
        if rules.worst(part["found"]) == "stop":
            continue
        wanted = {n for key in ("depends", "makedepends") for n in rules.each(src, key)}
        missing = not_from_arch(sorted(w for w in wanted if re.split(r"[<>=]", w)[0] not in src["pkgnames"]))
        parts[-1]["needs"] = sorted(wanted - set(missing))
        parts[-1]["run"] = sorted(set(rules.each(src, "depends")) - set(missing))
        names = {re.split(r"[<>=]", m)[0] for m in missing}
        parts[-1]["after"] = sorted(names)
        answers = ask_aur(sorted(n for n in names if rules.NAME.fullmatch(n)))
        for need in sorted(names):
            if need in answers:
                if need not in known:
                    waiting.append((need, answers[need]))
            else:
                found.append(["stop", "missing", need[:60], "" if this == name else this])
    mine = parts[0]
    plan = {"name": name, "result": rules.worst(found), "found": found, "parts": parts, "version": mine["version"], "when": mine["when"], "newer": mine.get("newer"), "arch": False,
            "about": clean(first.get("Description") or "", 200), "maintainer": first.get("Maintainer"), "votes": first.get("NumVotes", 0), "servers": sorted({s for p in parts for s in p.get("servers", [])}),
            "same": bool(installed) and mine.get("id") == installed.get("id"), "installed": bool(installed), "made": int(time.time())}
    write(CACHE / "plans" / f"{name}.json", plan)
    return plan


# --- building it ---

def in_order(parts):
    """What something else needs comes first."""
    out = []

    def add_one(part, above):
        for need in part.get("after", []):
            for other in parts:
                if need in other["names"] and other not in out and other["base"] not in above:
                    add_one(other, above | {other["base"]})
        if part not in out:
            out.append(part)

    for part in parts:
        add_one(part, {part["base"]})
    return out


def as_root(image, new, script, *args, internet=False, mounts=()):
    """Changes the small Arch itself (as its own "root", who is nobody outside) and keeps the result as a new image."""
    podman("rm", "-f", "--ignore", "myos-arch-change")
    podman("run", "--init", "--name=myos-arch-change", "--log-driver=none", "--security-opt=no-new-privileges", "--network=" + ("pasta" if internet else "none"), *mounts, image, "bash", "-euc", script, "_", *args)
    podman("commit", "-q", "--change", "LABEL org.myos.arch=app", "myos-arch-change", new)
    podman("rm", "-f", "--ignore", "myos-arch-change")


INSTALL = 'pacman -Syu --noconfirm --needed --asdeps "$@"; rm -rf /var/cache/pacman/pkg/*'


def build(part, made, work, before):
    """One recipe. made: folder with the finished packages of the ones before it. before: what those need from Arch."""
    base, folder = part["base"], CACHE / "recipes" / part["base"]
    now("get", work, part=base)
    image = BUILD
    as_root(BASE, image, INSTALL, "base-devel", *sorted({*part["needs"], *before}), internet=True)
    if any(made.iterdir()):
        as_root(image, image, "pacman -U --noconfirm --asdeps /made/*.pkg.tar", mounts=["-v", f"{made}:/made:ro,z"])
    # A recipe may name people whose signature counts. Their keys come with it, or from the server for such keys.
    script = """cd recipe; [ "$(git rev-parse HEAD)" = "$1" ]; shift
        for key in keys/pgp/*.asc; do [ ! -f "$key" ] || gpg -q --import "$key" || true; done
        for key in $(makepkg --printsrcinfo | sed -n 's/^\\s*validpgpkeys = //p'); do
            [[ "$key" =~ ^[0-9A-Fa-f]{16,64}$ ]] || continue
            gpg -q --list-keys "$key" >/dev/null 2>&1 || gpg -q --keyserver hkps://keyserver.ubuntu.com --recv-keys "$key" || true
        done
        makepkg --nobuild --nodeps --noconfirm"""
    done = in_box(folder, script, part["id"], internet=True, image=image, check=False)
    if done.returncode:
        said = done.stdout + done.stderr
        if "did not pass the validity check" in said or "FAILED" in said:
            raise Stop("A file that %1 downloads is not the one its recipe names. Nothing was installed.", base)
        raise Stop("Something that %1 needs could not be downloaded. Older versions are often taken away. Try again in a few days.", base)
    now("build", work, part=base)
    done = in_box(folder, "cd recipe; makepkg --noextract --nodeps --nocheck --holdver --noconfirm; ls /work/out", image=image, check=False)
    if done.returncode:
        raise Stop("Building %1 did not work. Many recipes want the internet for that, and here they do not get it.", base)
    names = in_box(folder, 'cd out; for f in *.pkg.tar; do [ -f "$f" ] && printf "%s\\t%s\\n" "$(pacman -Qpq "$f")" "$f"; done').stdout
    built = dict(line.split("\t", 1) for line in names.split("\n") if "\t" in line)
    for name in part["names"]:
        file = built.get(name, "")
        if not re.fullmatch(r"[A-Za-z0-9@._+:-]+\.pkg\.tar", file):
            raise Stop("Building %1 did not work. Many recipes want the internet for that, and here they do not get it.", base)
        copy_file(folder / "out" / file, made / file)


def copy_file(old, new):
    with open(os.open(old, os.O_RDONLY | os.O_NOFOLLOW), "rb") as a, open(new, "wb") as b:
        shutil.copyfileobj(a, b, 1 << 20)


def check_for_malware(made, work):
    """The same list that Windows programs are compared with. It also knows malware for Linux."""
    now("check", work)
    places = CACHE / "unpacked"
    shutil.rmtree(places, ignore_errors=True)
    places.mkdir(parents=True)
    podman("run", "--rm", *SEALED, "--network=none", "-v", f"{made}:/made:ro,z", "-v", f"{places}:/work:Z", BASE, "bash", "-euc",
           'for f in /made/*.pkg.tar; do d=/work/$(basename "$f"); mkdir -p "$d"; bsdtar -xf "$f" -C "$d" --no-same-permissions; done; find /work -type l -delete; chmod -R u+rwX /work')
    programs = []
    for path in places.rglob("*"):
        if path.is_file():
            with open(path, "rb") as f:
                if f.read(4)[:4] == b"\x7fELF" or path.suffix in (".js", ".py", ".sh") or f.seek(0) or f.read(2) == b"#!":
                    programs.append((path.stat().st_size, str(path)))
    said = "none"
    for start in range(0, len(programs), 1000):
        done = subprocess.run(["/usr/bin/python3", "-I", os.path.join(HERE, "malware.py"), "look", *(p for _, p in sorted(programs, reverse=True)[start:start + 1000])],
                              capture_output=True, text=True, check=False)
        try:
            answer = json.loads(done.stdout)
        except ValueError:
            answer = {"result": "failed"}
        log(done.stdout[-1500:], done.stderr[-500:])
        said = answer["result"] if answer["result"] == "known" or said != "known" else said
    shutil.rmtree(places, ignore_errors=True)
    return said


def clean(text, most=60):
    """Text from a stranger, for people to read: one line, nothing invisible."""
    text = "".join(c if unicodedata.category(c)[0] not in "CZ" else " " for c in str(text))
    return re.sub(r" +", " ", text).strip()[:most].strip()


def entries_of(folder, name, languages):
    """The app menu entries that a program brings: [{title, command, icon, class, terminal}]. Read as text, and nothing in there is trusted."""
    out = []
    for path in sorted((folder / "menu").glob("*.desktop"))[:20]:
        text = files_in(path.parent).get(path.name, "")
        group, values = None, {}
        for line in text.split("\n"):
            if line.startswith("["):
                group = line.strip()
            elif group == "[Desktop Entry]" and "=" in line:
                key, value = line.split("=", 1)
                values.setdefault(key.strip(), value.strip())
        if values.get("Type", "Application") != "Application" or "true" in (values.get("NoDisplay"), values.get("Hidden")) or not values.get("Exec"):
            continue
        # The rules for Exec are in the Desktop Entry Specification: quotes like in a shell, and %f and others for files.
        try:
            command = [re.sub(r"%[a-zA-Z]", "", part).replace("%%", "%") for part in shlex.split(values["Exec"].replace("\\\\", "\\"))]
        except ValueError:
            continue
        command = [part for part in command if part]
        if not command:
            continue
        title = next((values[f"Name[{one}]"] for one in languages if values.get(f"Name[{one}]")), values.get("Name", name))
        out.append({"title": clean(title) or name, "command": command, "class": clean(values.get("StartupWMClass", path.stem), 100), "file": path.stem,
                    "terminal": values.get("Terminal") == "true"})
    return out


MENU_OUT = """
mkdir -p /out/menu; cd /out/menu
pacman -Qlq "$1" | grep -E '^/usr/share/applications/[^/]+\\.desktop$' | while read -r f; do
    cp -L "$f" . || continue
    icon=$(sed -n 's/^Icon=//p' "$f" | head -n 1); best=
    if [[ "$icon" == /* ]]; then best=$icon; else
        for place in $(printf '/usr/share/icons/hicolor/%s/apps ' 256x256 512x512 128x128 scalable 192x192 96x96 64x64 48x48) /usr/share/pixmaps; do
            for kind in png svg; do [[ -n "$best" || ! -f "$place/$icon.$kind" ]] || best=$place/$icon.$kind; done
        done
    fi
    [[ ! -f "$best" ]] || cp -L "$best" "$(basename "$f" .desktop).${best##*.}"
done
pacman -Qlq "$1" | grep -E '^/usr/bin/[^/]+$' | sed 's|.*/||' >programs
chmod -R u+rwX .
"""


def picture(folder, stem, new):
    """Its icon, redrawn by our own closed reader for pictures (glycin), so that the desktop never opens a file from a stranger."""
    for kind in ("png", "svg"):
        old = folder / "menu" / f"{stem}.{kind}"
        if old.is_file() and not old.is_symlink():
            out = Path(os.environ.get("TMPDIR", "/tmp")) / f"myos-arch-{os.getpid()}.png"
            subprocess.run(["glycin-thumbnailer", "-i", old.as_uri(), "-o", str(out), "-s", "256"], capture_output=True, timeout=60, check=False)
            if out.is_file() and out.stat().st_size:
                shutil.move(out, new)
                return str(new)
    return "org.myos.arch"


def put_in_menu(name, entries):
    """Our own entries. Nothing that comes from the program is in the command, only the name that was checked and a number."""
    take_out_of_menu(name)
    MENU.mkdir(parents=True, exist_ok=True)
    about = words("From the AUR, in its own box")
    for i, one in enumerate(entries):
        window = re.sub(r"[^A-Za-z0-9._ -]", "", one["class"])
        lines = ["[Desktop Entry]", "Type=Application", f"Name={one['title']}", f"Comment={about}", f"Exec=/usr/bin/python3 -I {HERE}/arch-box.py open {name} {i}",
                 f"Icon={one['icon']}", f"StartupWMClass={window}", "Categories=Utility;", f"X-Myos-Arch={name}"]
        (MENU / f"myos-arch-{box_of(name)}-{i}.desktop").write_text("\n".join(lines) + "\n", encoding="utf-8")
    subprocess.run(["update-desktop-database", "-q", str(MENU)], check=False, capture_output=True)


def take_out_of_menu(name):
    for old in MENU.glob(f"myos-arch-{box_of(name)}-*.desktop"):
        old.unlink(missing_ok=True)


def tidy():
    """What is only needed while something is made. Also after it went wrong or was stopped: it can be more than a gigabyte."""
    podman("rm", "-f", "--ignore", "-t", "1", "myos-arch-work", "myos-arch-change", check=False)
    podman("rmi", "-f", BUILD, check=False)
    podman("image", "prune", "-f", "--filter", "label=org.myos.arch", check=False)
    for old in ("made", "menu", "recipes", "unpacked", "plans"):  # without its recipe, a plan is worth nothing
        shutil.rmtree(CACHE / old, ignore_errors=True)


def add(name):
    if not rules.NAME.fullmatch(name):
        raise Stop("There is no program with exactly this name.")
    plan = read(CACHE / "plans" / f"{name}.json")
    if not plan or plan["result"] not in ("nothing", "ask") or time.time() - plan["made"] > 86400:
        raise Stop("Please look at it again first.")
    if room() < 3e9:
        raise Stop("Your drive is too full for this. It needs 3 GB of room.")
    made = CACHE / "made"
    shutil.rmtree(made, ignore_errors=True)
    made.mkdir(parents=True)
    set_up(fresh=True)
    before = set()
    for part in in_order(plan["parts"]):
        build(part, made, name, before)
        before.update(part["run"])
    if plan["parts"]:
        if check_for_malware(made, name) == "known":
            raise Stop("Known malware was found in %1. Nothing was installed.", name)
    now("box", name)
    image, new = image_of(name), image_of(name) + ":new"
    as_root(BASE, new, INSTALL, *(plan["needs"] if plan["arch"] else sorted({n for p in plan["parts"] for n in p["run"]}) or ["bash"]), internet=True)
    if plan["parts"]:
        # Without the internet: a recipe may bring a script that runs right here.
        as_root(new, new, "pacman -U --noconfirm /made/*.pkg.tar", mounts=["-v", f"{made}:/made:ro,z"])
    app, out = DATA / "apps" / name, CACHE / "menu"
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    podman("run", "--rm", *SEALED, "--network=none", "-v", f"{out}:/out:Z", new, "bash", "-uc", MENU_OUT, "_", name)
    language = os.environ.get("LANG", "").split(".")[0]
    entries = entries_of(out, name, [language, language.split("_")[0]])
    if not entries:
        commands = [c for c in (out / "menu/programs").read_text(encoding="utf-8", errors="replace").split("\n") if re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._+-]{0,40}", c)]
        entries = [{"title": name, "command": ["bash", "-i"], "class": "foot", "file": "", "terminal": True, "shell": True, "commands": commands[:20]}]
    (app / "home").mkdir(parents=True, exist_ok=True)
    for i, one in enumerate(entries):
        one["icon"] = picture(out, one["file"], app / f"icon-{i}.png") if one["file"] else "org.myos.arch"
    version = plan.get("version") or podman("run", "--rm", *SEALED, "--network=none", new, "pacman", "-Q", "--", name).stdout.split(" ")[-1].strip()
    podman("rm", "-f", "--ignore", "-t", "2", box_of(name))
    podman("tag", new, image)
    podman("rmi", new, check=False)
    write(app / "info.json", {"name": name, "version": version, "when": plan.get("when") or int(time.time()), "id": plan["parts"][0]["id"] if plan["parts"] else "", "arch": plan["arch"], "entries": entries,
                              "about": plan.get("about", ""), "parts": {p["base"]: {k: p[k] for k in ("maintainer", "servers", "fetchers", "id")} for p in plan["parts"]}, "added": int(time.time())})
    put_in_menu(name, entries)
    return entries[0]["title"]


# --- opening it ---

def seccomp():
    """What programs may ask the kernel for: Podman's own list. Browsers and everything made like them (Electron) lock up their own web pages
    with a feature that this list leaves out. Without it they would run less closed than with it, so that feature is allowed."""
    place = DATA / "kernel.json"
    base = json.loads(Path("/usr/share/containers/seccomp.json").read_text(encoding="utf-8"))
    extra = {"clone", "clone3", "unshare", "chroot"}
    for one in base["syscalls"]:
        one["names"] = [n for n in one["names"] if n not in extra]
    base["syscalls"] = [one for one in base["syscalls"] if one["names"]] + [{"names": sorted(extra), "action": "SCMP_ACT_ALLOW"}]
    if read(place) != base:
        write(place, base)
    return place


def links(pipe):
    """Opens web addresses that the program hands over, in the browser outside. Only those, and not faster than a person clicks."""
    last = 0
    while True:
        try:
            with open(pipe, encoding="utf-8", errors="replace") as f:
                for line in f:
                    link = line.strip()
                    if len(link) < 4000 and re.fullmatch(r"https?://[A-Za-z0-9.-]+(?::\d+)?(?:[/?#][!-~]*)?", link) and time.monotonic() - last > 2:
                        last = time.monotonic()
                        subprocess.Popen(["xdg-open", link], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            return


def windows_in(group):
    """How many windows the programs in this group have. None: the desktop does not say."""
    try:
        with socket.socket(socket.AF_UNIX) as ask:
            ask.settimeout(5)
            ask.connect(os.environ["NIRI_SOCKET"])
            ask.sendall(b'"Windows"\n')
            windows = json.loads(ask.makefile("rb").readline())["Ok"]["Windows"]
    except (OSError, KeyError, TypeError, ValueError):
        return None
    found = 0
    for window in windows:
        try:
            found += f"{group}/" in Path(f"/proc/{int(window['pid'])}/cgroup").read_text(encoding="ascii").replace("\n", "/")
        except (OSError, KeyError, TypeError, ValueError):
            pass  # closed just now
    return found


def end_when_hidden(box, wait=10, times=3, times_unseen=12):
    """Some programs hide in a corner of the bar when their window is closed. A box has no such corner, so nobody would see them again.
    One that still does something, such as a call or a game that loads, may go on. One that never had a window gets more time for it."""
    group, seen, quiet, before = "", False, 0, None
    while True:
        time.sleep(wait)
        if not group:
            group = podman("inspect", "-f", "{{.State.CgroupPath}}", box, check=False, quiet=True).stdout.strip()
            if not group:
                continue
        count = windows_in(group)
        try:
            used = int(re.search(r"^usage_usec (\d+)", Path("/sys/fs/cgroup", group.lstrip("/"), "cpu.stat").read_text(encoding="ascii"), re.M)[1])
        except (OSError, TypeError):
            return  # it has ended by itself
        busy, before = before is None or used - before > wait * 50_000, used  # 5 % of one core
        seen = seen or bool(count)
        quiet = quiet + 1 if count == 0 and not busy else 0
        if quiet >= (times if seen else times_unseen):
            podman("exec", box, "start", "--end", check=False, quiet=True)
            return


def open_app(name, number=0):
    info = rules.NAME.fullmatch(name) and read(DATA / "apps" / name / "info.json")
    if not info or not 0 <= number < len(info["entries"]):
        raise Stop("This program is not here any more.")
    entry, app, box = info["entries"][number], DATA / "apps" / name, box_of(name)
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    command = [*entry["command"]] if entry.get("shell") else ["start", *entry["command"]]
    talk = ["-it"] if entry["terminal"] else []
    if entry["terminal"] and not os.isatty(0):
        os.execvp("foot", ["foot", "--app-id=foot", "--title", entry["title"], "/usr/bin/python3", "-I", os.path.realpath(__file__), "open", name, str(number)])
    if entry.get("commands"):
        print(words("Type one of these and press Enter: %1", ", ".join(entry["commands"])), flush=True)
    if podman("container", "exists", box, check=False, quiet=True).returncode == 0:
        os.execvp("podman", ["podman", "exec", *talk, box, *command])

    door = runtime / "myos-arch" / box
    shutil.rmtree(door, ignore_errors=True)
    door.mkdir(parents=True, mode=0o700)
    import sealed_door
    try:
        keep = sealed_door.make(str(door / "wayland-0"), box)
    except (OSError, KeyError) as e:
        # Never the open one instead: then it could take pictures of the screen and type.
        raise Stop("The desktop did not give %1 a closed window. Log out and in again, then try once more.", entry["title"]) from e
    os.mkfifo(door / "links", 0o600)
    shared = HOME / words("Arch files") / name
    shared.mkdir(parents=True, exist_ok=True)
    home = app / "home"
    home.mkdir(parents=True, exist_ok=True)
    for place in ("Documents", "Downloads"):
        if not os.path.lexists(home / place):
            os.symlink("Files", home / place)
    (home / "Files").mkdir(exist_ok=True)
    args = ["run", "--rm", "--init", f"--name={box}", *talk, *SEALED, label_of(name), f"--security-opt=seccomp={seccomp()}", "--read-only", "--tmpfs=/tmp:rw,mode=1777", "--shm-size=1g", "--network=pasta",
            "-v", f"{home}:/home/user:Z", "-v", f"{shared}:/home/user/Files:Z", "-v", f"{door}:/run/myos:Z", "-w", "/home/user"]
    env = {"HOME": "/home/user", "USER": "user", "LANG": os.environ.get("LANG", "C.UTF-8"), "XDG_RUNTIME_DIR": "/run/myos", "WAYLAND_DISPLAY": "wayland-0", "XDG_SESSION_TYPE": "wayland",
           "XDG_CURRENT_DESKTOP": "niri", "ELECTRON_OZONE_PLATFORM_HINT": "auto", "MOZ_ENABLE_WAYLAND": "1", "GSETTINGS_BACKEND": "keyfile", "GTK_USE_PORTAL": "0"}
    if (runtime / "pulse/native").exists():
        sealed_door.sound(str(door / "sound"), str(runtime / "pulse/native"))
        env["PULSE_SERVER"] = "unix:/run/myos/sound"
    if time.tzname[0] and os.path.exists("/etc/localtime"):
        args += ["--tz=local"]
    for card in sorted(Path("/dev/dri").glob("renderD*")) if os.path.isdir("/dev/dri") else []:
        args += ["--device", str(card)]
    for key, value in env.items():
        args += ["-e", f"{key}={value}"]
    threading.Thread(target=links, args=(door / "links",), daemon=True).start()
    if not talk:
        threading.Thread(target=end_when_hidden, args=(box,), daemon=True).start()
    if talk:
        # Closing the window of the terminal ends Podman's own part here, but not the box. So this one has to outlive the window for a moment.
        signal.signal(signal.SIGHUP, lambda *_: None)
    began = time.monotonic()
    done = subprocess.run(["podman", *args, image_of(name), *command], stderr=None if talk else subprocess.PIPE, text=True, errors="replace", check=False)
    if talk:
        subprocess.run(["podman", "rm", "-f", "--ignore", "-t", "2", box], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    os.close(keep)
    shutil.rmtree(door, ignore_errors=True)
    if done.returncode and not talk:
        log((done.stderr or "")[-4000:])
        if time.monotonic() - began < 20:
            raise Stop("%1 did not start. Not everything runs in a box.", entry["title"])


# --- the rest ---

def remove(name):
    if not rules.NAME.fullmatch(name):
        raise Stop("This program is not here any more.")
    take_out_of_menu(name)
    podman("rm", "-f", "--ignore", "-t", "2", box_of(name), check=False)
    podman("rmi", "-f", image_of(name), check=False)
    podman("unshare", "rm", "-rf", "--", str(DATA / "apps" / name), check=False)
    shutil.rmtree(DATA / "apps" / name, ignore_errors=True)
    podman("image", "prune", "-f", "--filter", "label=org.myos.arch", check=False)
    # The shared folder can hold things that people made. Only an empty one goes.
    for place in (HOME / words("Arch files") / name, HOME / words("Arch files")):
        try:
            place.rmdir()
        except OSError:
            pass


def images_from_arch():
    """The images from Arch itself that a small Arch was made of, also the ones of earlier versions of this system."""
    return podman("images", "-q", "--filter", "reference=ghcr.io/archlinux/archlinux", check=False).stdout.split()


def remove_all():
    for app in sorted((DATA / "apps").glob("*")):
        remove(app.name)
    images = podman("images", "-q", "--filter", "label=org.myos.arch", check=False).stdout.split()
    if images:
        podman("rmi", "-f", *images, check=False)
    podman("image", "prune", "-f", "--filter", "label=org.myos.arch", check=False)
    start = re.search(r"^FROM (\S+)", Path(HERE, "arch/Containerfile").read_text(encoding="utf-8"), re.M)
    podman("rmi", "-f", *{start[1], *(images_from_arch())}, check=False)
    podman("unshare", "rm", "-rf", "--", str(DATA), str(CACHE), check=False)


def working():
    done = subprocess.run(["systemctl", "--user", "show", "-P", "ActiveState", JOB], capture_output=True, text=True, check=False)
    return done.stdout.strip() in ("active", "activating", "deactivating")


def info():
    apps = [a for p in sorted((DATA / "apps").glob("*/info.json")) if (a := read(p))]
    state = read(STATE) or {"step": 0}
    if state["step"] and not working():
        state = {"step": 0}
    return {"set": there(BASE), "room": room(), "now": state, "apps": [{"name": a["name"], "title": a["entries"][0]["title"], "version": a["version"], "when": a["when"], "about": a.get("about", ""),
                                                                       "icon": a["entries"][0].get("icon", ""), "arch": a["arch"], "terminal": a["entries"][0]["terminal"]} for a in apps]}


def work(what, name=""):
    """As a job of its own, with what it said at the end in the file that the window reads."""
    if working():
        return
    now("read" if what == "look" else "set-up", name)
    subprocess.run(["systemd-run", "--user", "--collect", "--quiet", f"--unit={JOB}", "-p", "Nice=10", "-p", "IOSchedulingClass=idle", "-p", "KillMode=mixed", "-p", "OOMPolicy=continue",
                    *(f"--setenv={k}={v}" for k, v in os.environ.items() if k in ("MYOS_AUR", "LANG", "LC_ALL", "LC_MESSAGES")),
                    "/usr/bin/python3", "-I", os.path.realpath(__file__), "do", what, *([name] if name else [])], check=True)


def tell(title, text):
    subprocess.run(["notify-send", f"--app-name={words('Arch box')}", "--icon=org.myos.arch", title, text], check=False, capture_output=True)


def do(what, name=""):
    end = {"what": what, "name": name}
    try:
        if what == "set-up":
            set_up()
            end["result"] = "done"
            tell(words("%1 is ready", words("Arch box")), words("You find it in the app menu."))
        elif what == "look":
            end.update(plan={k: v for k, v in look(name).items() if k != "parts"}, result="looked")
        elif what == "add":
            try:
                title = add(name)
            finally:
                tidy()
            end.update(result="added", title=title)
            tell(words("%1 is ready", title), words("You find it in the app menu."))
    except Stop as e:
        end.update(result="stopped", text=words(*map(str, e.args)))
    except (subprocess.SubprocessError, OSError, KeyError, ValueError) as e:
        log(repr(e))
        end.update(result="stopped", text=words("That did not work."))
    now(**{"name": name, "end": end})
    if end["result"] == "stopped" and what != "look":  # the window may be closed by now
        tell(words("%1 was not installed", name or words("Arch box")), end["text"])


def main():
    what, *rest = sys.argv[1:] or [""]
    DATA.mkdir(parents=True, exist_ok=True)
    if what == "info":
        print(json.dumps(info(), ensure_ascii=False))
    elif what == "work" and rest and rest[0] in ("set-up", "look", "add"):
        work(*rest[:2])
    elif what == "stop":
        subprocess.run(["systemctl", "--user", "stop", JOB], check=False)
        tidy()
        now()
    elif what == "do" and rest:
        do(*rest[:2])
    elif what == "open" and rest:
        try:
            open_app(rest[0], int(rest[1]) if rest[1:] else 0)
        except Stop as e:
            said = words(*map(str, e.args))
            log(said)
            subprocess.run(["notify-send", f"--app-name={words('Arch box')}", "--icon=org.myos.arch", words("Arch box"), said], check=False)
            sys.exit(1)
    elif what in ("set-up", "look", "add", "remove", "remove-all"):
        with open(DATA / "lock", "w", encoding="ascii") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            try:
                if what == "set-up":
                    set_up()
                elif what == "look" and rest:
                    print(json.dumps(look(rest[0]), ensure_ascii=False))
                elif what == "add" and rest:
                    try:
                        add(rest[0])
                    finally:
                        tidy()
                elif what == "remove" and rest:
                    remove(rest[0])
                elif what == "remove-all":
                    remove_all()
            except Stop as e:
                sys.exit(words(*map(str, e.args)))
    else:
        sys.exit(__doc__)


signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
main()
