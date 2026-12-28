"""What speaks against a program from the AUR, Arch's collection of recipes that anyone can upload. Only reads text, runs nothing.

Used by arch-box.py, tried out by tests/check-arch-rules.py.

In June 2026 attackers took over recipes that nobody looked after any more and added one line, a dependency from npm that looked normal. So
most of this is about who changed a recipe and when, and about programs that get fetched from yet another place. It finds what others have
seen before and what looks odd. What protects the PC is the closed box, not this.

Everything here says one of two things: "stop" (it is not installed) or "ask" (the person reads it and decides).
"""
import re

DAY = 86400
WAIT = 14  # days that a version has to be out. Most attacks were noticed within a few.
NEW_HANDS = 60  # days after which a new person counts as known

NAME = re.compile(r"[a-z0-9@_+][a-z0-9@._+-]{0,99}")

# Where logins, keys and money are. No recipe has a reason to name these.
SECRETS = re.compile(r"""\.ssh/|\.ssh\b(?!\w)|id_(?:rsa|ed25519|ecdsa)|\.gnupg/private|\.password-store|\.local/share/keyrings|kwallet-query|kwalletcli|kwalletd/|\.kwl\b|secret-tool\s+(?:search|lookup)|\.aws/|\.kube/|\.netrc|
    \.git-credentials|\.docker/config|Login\ Data|cookies\.sqlite|logins\.json|key4\.db|Local\ State|\.mozilla/|\.config/(?:google-chrome|chromium|BraveSoftware)|
    wallet\.dat|\.electrum|\.ethereum|\.bitcoin|metamask|/etc/shadow|\.bash_history|\.zsh_history|Local\ Storage""", re.X | re.I)

# Text that hides what it does, or runs something straight from the internet.
SHELL = r"(?:sudo\s+)?(?:/\S*/)?(?:ba|z|da|k)?sh\b|python[0-9.]*\b|perl\b|node\b|ruby\b"
HIDDEN = (
    re.compile(r"base(?:64|32)\s+(?:-d|-di|--decode|-D)\b"),
    re.compile(r"\bxxd\s+(?:-\w+\s+)*-\w*r"),
    re.compile(r"openssl\s+enc\s+(?:\S+\s+)*-d\b"),
    re.compile(r"(?:\\x[0-9a-fA-F]{2}){8,}"),
    re.compile(r"(?:\\[0-7]{3}){8,}"),
    re.compile(r"[A-Za-z0-9+/]{240,}={0,2}"),
    re.compile(r"\beval\b[^\n]*(?:\$\(|`)"),
    re.compile(r"\|\s*rev\s*\|"),
)
STRAIGHT = (
    re.compile(r"(?:curl|wget|fetch)\b[^\n|;&]*\|\s*(?:" + SHELL + ")"),
    re.compile(r"(?:" + SHELL + r")\s+(?:-c\s+)?[\"']?(?:<\(|\$\(|`)\s*(?:curl|wget)\b"),
    re.compile(r"(?:source|\.)\s+<\(\s*(?:curl|wget)\b"),
    re.compile(r"/dev/(?:tcp|udp)/"),
    re.compile(r"\b(?:nc|ncat|netcat|socat)\b[^\n]*(?:-e|exec:)", re.I),
)
# Things that only make sense for someone who wants to stay or to hide. None of them works in the box.
DEEP = re.compile(r"\bbpftool\b|\binsmod\b|\bmodprobe\b|ld\.so\.preload|\bLD_PRELOAD=\S*(?:/tmp|/dev/shm|/var/tmp)|/etc/sudoers|\bcrontab\b|authorized_keys")
# Programs that fetch programs. The word at the start of a command, not inside a text or a name.
FETCHERS = {
    "npm": re.compile(r"\b(?:npm|npx|pnpm|yarn|bun|bunx)\s+(?:-\S+\s+|--\S+\s+)*(?:i|ci|install|add|exec|dlx|x|create)\b|\bnpx\s+\S|\bbunx\s+\S|^\s*yarn\s*$", re.M),
    "PyPI": re.compile(r"\b(?:pip[0-9.]*|pipx|uv|poetry)\s+(?:-\S+\s+)*(?:install|download|sync|add|tool|run|pip)\b"),
    "crates.io": re.compile(r"\bcargo\s+(?:\+\S+\s+)?(?:-\S+\s+)*(?:install|fetch|add)\b"),
    "Go": re.compile(r"\bgo\s+(?:get|install|mod\s+(?:download|vendor|tidy))\b"),
    "RubyGems": re.compile(r"\b(?:gem|bundle)\s+install\b"),
}
DOWNLOADS = re.compile(r"\b(?:curl|wget|aria2c)\s+(?!\S*--version)[^\n]*(?:https?|ftp)://", re.I)
VCS = ("git", "hg", "svn", "bzr", "fossil")
SUMS = ("cksums", "md5sums", "sha1sums", "sha224sums", "sha256sums", "sha384sums", "sha512sums", "b2sums")


def without_notes(text):
    """The commands without what people wrote next to them. A # inside a word or quotes is not a note."""
    lines = []
    for line in text.split("\n"):
        quote = None
        for i, c in enumerate(line):
            if quote:
                quote = None if c == quote else quote
            elif c in "\"'":
                quote = c
            elif c == "#" and (i == 0 or line[i - 1].isspace()):
                line = line[:i]
                break
        lines.append(line)
    # A command can go on in the next line.
    return re.sub(r"\\\n\s*", " ", "\n".join(lines))


def recipe(text):
    """What makepkg says about a recipe (--printsrcinfo): {"pkgbase": ..., "depends": [...], ...}. The parts of a split one are put together."""
    out = {"pkgnames": []}
    for line in text.split("\n"):
        if " = " not in line:
            continue
        key, value = (part.strip() for part in line.split(" = ", 1))
        if key == "pkgname":
            out["pkgnames"].append(value)
        elif key in ("pkgbase", "pkgver", "pkgrel", "epoch", "url", "pkgdesc"):
            out.setdefault(key, value)
        else:
            out.setdefault(key, []).append(value)
    out["version"] = (out["epoch"] + ":" if out.get("epoch") else "") + out.get("pkgver", "?") + "-" + out.get("pkgrel", "?")
    return out


def each(srcinfo, key):
    """Lists such as "source", for every PC and only for this kind."""
    return srcinfo.get(key, []) + srcinfo.get(key + "_x86_64", [])


def downloads(srcinfo):
    """Where a recipe gets its files: [(address, server, kind, checked)]. Files that come with the recipe itself are not in it."""
    out = []
    for suffix in ("", "_x86_64"):
        sources = srcinfo.get("source" + suffix, [])
        sums = [srcinfo[s + suffix] for s in SUMS if srcinfo.get(s + suffix)]
        signed = {s.split("::", 1)[0].removesuffix(".sig").removesuffix(".asc") for s in sources if re.search(r"\.(?:sig|asc|sign)(?:$|::|[?#])", s)}
        for i, one in enumerate(sources):
            address = one.split("::", 1)[-1]
            found = re.match(r"(?:(\w+)\+)?([a-z][a-z0-9+.-]*)://(?:[^/@]*@)?\[?([^/:\]]+)", address, re.I)
            if not found:
                continue
            kind = found[1] if found[1] in VCS else found[2].lower() if found[2].lower() in VCS else None
            checked = any(i < len(s) and s[i] != "SKIP" for s in sums)
            if kind:  # one exact state of the code is as good as a checksum
                checked = checked or bool(re.search(r"#(?:commit=[0-9a-f]{40}|tag=)", address))
            if not checked and srcinfo.get("validpgpkeys"):
                checked = one.split("::", 1)[0] in signed or bool(re.search(r"\.(?:sig|asc|sign)$", one.split("::", 1)[0])) or (kind is not None and "?signed" in address)
            out.append((address, found[3].lower(), kind, checked))
    return out


def servers(srcinfo):
    return sorted({server for _, server, _, _ in downloads(srcinfo)})


def fetchers(files):
    text = "\n".join(without_notes(t) for t in files.values())
    return sorted(name for name, rule in FETCHERS.items() if rule.search(text))


def choose(history, now):
    """The newest state that is out for long enough. history: newest first, [{"id", "when", "who"}]. None when all are too new."""
    return next((one for one in history if now - one["when"] >= WAIT * DAY), None)


def about_people(info, history, now, before=None):
    """Who looks after this recipe? info: what the AUR says about it. before: what was noted when it was installed."""
    out = []
    if not info.get("Maintainer"):
        out.append(("stop", "nobody"))
    elif before and before.get("maintainer") and info["Maintainer"] != before["maintainer"]:
        out.append(("stop", "other", before["maintainer"], info["Maintainer"]))
    elif history:
        # Someone who never changed it before, and does since a few weeks. Names can be made up, so this only helps against lazy ones.
        first = {}
        for one in reversed(history):
            first.setdefault(one["who"], one["when"])
        newest = history[0]
        others = [who for who, when in first.items() if who != newest["who"] and when < first[newest["who"]]]
        if others and now - first[newest["who"]] < NEW_HANDS * DAY:
            out.append(("stop", "new-hands", int((now - first[newest["who"]]) // DAY)))
    if info.get("OutOfDate"):
        out.append(("ask", "old"))
    if info.get("NumVotes", 0) < 10:
        out.append(("ask", "few", info.get("NumVotes", 0)))
    return out


def about_recipe(srcinfo, files, before=None):
    """What does it do? files: {name: text} of everything that comes with the recipe. before: {"servers", "fetchers"} of the installed one."""
    out = []
    for name, text in sorted(files.items()):
        plain = without_notes(text) if not name.endswith((".md", ".txt", ".html")) else ""
        if found := SECRETS.search(plain):
            out.append(("stop", "secrets", name, found[0].strip()))
        if any(rule.search(plain) for rule in STRAIGHT):
            out.append(("stop", "straight", name))
        if any(rule.search(plain) for rule in HIDDEN):
            out.append(("stop", "hidden", name))
        if found := DEEP.search(plain):
            out.append(("stop", "deep", name, found[0].strip()))
    get, more = downloads(srcinfo), fetchers(files)
    if before is not None:
        if new := sorted(set(servers(srcinfo)) - set(before.get("servers", []))):
            out.append(("ask", "new-servers", ", ".join(new)))
        if new := sorted(set(more) - set(before.get("fetchers", []))):
            out.append(("stop", "new-fetchers", ", ".join(new)))
    elif more:
        out.append(("ask", "fetchers", ", ".join(more)))
    if any(DOWNLOADS.search(without_notes(t)) for t in files.values()):
        out.append(("ask", "own-downloads"))
    if any(kind and not checked for _, _, kind, checked in get):
        out.append(("ask", "newest-code"))
    if loose := sorted({server for _, server, kind, checked in get if not kind and not checked}):
        out.append(("ask", "unchecked", ", ".join(loose)))
    return out


def worst(found):
    return "stop" if any(one[0] == "stop" for one in found) else "ask" if found else "nothing"
