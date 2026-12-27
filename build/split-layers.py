#!/usr/bin/python3
"""Packs what we add to the base image into many parts instead of one, so an update downloads only what changed.

  split-layers.py DIR OWNERS BELOW     DIR is an image as "skopeo copy ... dir:DIR" writes it. Changed in place.

OWNERS says which package a file is from: "SOURCE PACKAGE<tab>PATH" on each line.
BELOW is how many of the first layers stay as they are.
Every file goes to exactly one part, byte for byte with its owner, rights and attributes. Only the time stamps
become 0, because every build has other ones. An installed system never has them anyway.
Fedora's own tool for this fails on packages that are there for 32 and 64 bits.
"""
import collections, hashlib, json, os, sys

OWN_PART = 25_000_000   # packages this big get a part of their own
SHARED = 24             # the others share these. Which one depends on the name alone, so it never moves.
WORTH_IT = 50_000_000   # smaller layers stay as they are
MOVED = (("bin/", "usr/bin/"), ("sbin/", "usr/bin/"), ("usr/sbin/", "usr/bin/"), ("lib/", "usr/lib/"), ("lib64/", "usr/lib64/"))
# Made again by every build, from everything that is installed.
ALWAYS_NEW = ("usr/share/rpm/", "usr/lib/sysimage/", "etc/udev/hwdb.bin", "usr/lib/udev/hwdb.bin", "etc/ld.so.cache")


def plain(path):
    path = path.lstrip("/")
    path = path[2:] if path.startswith("./") else path
    for old, new in MOVED:
        if path.startswith(old):
            return new + path[len(old):]
    return path.rstrip("/")


def number(field):
    if field[0] & 0x80:
        return int.from_bytes(bytes([field[0] & 0x7F]) + field[1:], "big")
    return int(field.strip(b" \0") or b"0", 8)


def text(field):
    return field.split(b"\0", 1)[0].decode("utf-8", "surrogateescape")


def pax(data):
    found = {}
    while data:
        length = int(data.split(b" ", 1)[0])
        name, value = data[:length][data.index(b" ") + 1:-1].split(b"=", 1)
        found[name.decode()] = value
        data = data[length:]
    return found


def without_times(data):
    out = b""
    while data:
        length = int(data.split(b" ", 1)[0])
        name = data[data.index(b" ") + 1:data.index(b"=")]
        if name not in (b"mtime", b"atime", b"ctime"):
            out += data[:length]
        data = data[length:]
    return out


def header(block, size=None):
    """The same header without its time stamp (and with another size)."""
    block = bytearray(block)
    if size is not None:
        block[124:136] = b"%011o\0" % size
    block[136:148] = b"%011o\0" % 0
    block[148:156] = b" " * 8
    block[148:156] = b"%06o\0 " % sum(block)
    return bytes(block)


def pad(size):
    return (512 - size % 512) % 512


def entries(file):
    """Everything in a tar file: name, kind, link target, the headers as bytes, where its content starts, its size."""
    before, extra, long_name, long_link = b"", {}, None, None
    while True:
        block = file.read(512)
        if len(block) < 512 or block == b"\0" * 512:
            return
        size, kind = number(block[124:136]), block[156:157]
        if kind in b"xLK" and kind:
            data = file.read(size)
            file.seek(pad(size), 1)
            if kind == b"x":
                extra.update(pax(data))
                data = without_times(data)
                if data:
                    before += header(block, len(data)) + data + b"\0" * pad(len(data))
            else:
                if kind == b"L":
                    long_name = text(data)
                else:
                    long_link = text(data)
                before += header(block) + data + b"\0" * pad(len(data))
            continue
        if kind not in (b"0", b"\0", b"1", b"2", b"3", b"4", b"5", b"6"):
            raise SystemExit(f"Unknown kind of entry in a layer: {kind!r}")
        name = text(block[0:100])
        if block[257:263] == b"ustar\0" and block[345]:
            name = text(block[345:500]) + "/" + name
        link = text(block[157:257])
        name = extra["path"].decode("utf-8", "surrogateescape") if "path" in extra else long_name or name
        link = extra["linkpath"].decode("utf-8", "surrogateescape") if "linkpath" in extra else long_link or link
        size = int(extra["size"]) if "size" in extra else size
        size = size if kind in (b"0", b"\0") else 0
        yield name, kind, link, before + header(block), file.tell(), size
        file.seek(size + pad(size), 1)
        before, extra, long_name, long_link = b"", {}, None, None


def split(path, owners, folder):
    found = collections.OrderedDict()
    with open(path, "rb") as file:
        for name, *rest in entries(file):
            key = name.strip("/").removeprefix("./")
            if key in found:
                raise SystemExit(f"Twice in one layer: {name}")
            found[key] = rest
    sizes = collections.Counter()
    owner = {}
    for name, (kind, link, _, _, size) in found.items():
        if kind == b"5":
            continue
        base = name.rsplit("/", 1)[-1]
        if base.startswith(".wh."):
            owner[name] = "removed"  # "this file is gone": first, so nothing that comes later is taken away
        elif plain(name).startswith(ALWAYS_NEW):
            owner[name] = "lists"
        elif plain(name) in owners:
            owner[name] = owners[plain(name)]
        elif size >= OWN_PART:
            owner[name] = "file " + base
        else:
            owner[name] = "ours" if "myos" in name or name.startswith("etc/skel/") else "without a package"
        sizes[owner[name]] += size
    for name, (kind, link, *_) in found.items():
        if kind == b"1":  # a second name for a file has to be next to it
            target = link.strip("/").removeprefix("./")
            if target not in owner:
                raise SystemExit(f"{name} is another name for {target}, which is not in this layer")
            owner[name] = owner[target]

    def part_of(who):
        if who in ("removed", "ours", "lists", "without a package") or who.startswith("file "):
            return who
        if sizes[who] >= OWN_PART:
            return "package " + who
        return "shared %02d" % (int.from_bytes(hashlib.sha256(who.encode()).digest()[:4], "big") % SHARED)

    parts = collections.defaultdict(set)
    for name, who in owner.items():
        parts[part_of(who)].add(name)
    # A folder goes into every part that has something in it. Empty ones, and those that hold only folders, go once.
    placed = set()
    for names in parts.values():
        for name in list(names):
            while "/" in name:
                name = name.rsplit("/", 1)[0]
                if name in names:
                    break
                if name in found:
                    names.add(name); placed.add(name)
    parts["folders"] = set()
    for name, (kind, *_) in found.items():
        if kind == b"5" and name not in placed:
            while name:
                if name in found:
                    parts["folders"].add(name)
                name = name.rpartition("/")[0]
    order = sorted((part for part in parts if parts[part]), key=lambda part: (part != "removed", part != "folders", part))
    done = []
    with open(path, "rb") as file:
        for part in order:
            new = os.path.join(folder, "part")
            digest = hashlib.sha256()
            total = 0
            with open(new, "wb") as out:
                def write(data):
                    nonlocal total
                    out.write(data); digest.update(data); total += len(data)
                for name in sorted(parts[part], key=lambda name: (found[name][0] == b"1", name)):
                    kind, _, head, start, size = found[name]
                    write(head)
                    file.seek(start)
                    left = size
                    while left:
                        data = file.read(min(left, 1 << 20))
                        if not data:
                            raise SystemExit("The layer ends too early")
                        write(data); left -= len(data)
                    write(b"\0" * pad(size))
                write(b"\0" * 1024)
            os.rename(new, os.path.join(folder, digest.hexdigest()))
            done.append((part, digest.hexdigest(), total))
    files = sum(1 for rest in found.values() if rest[0] != b"5")
    if sum(len([n for n in parts[p] if found[n][0] != b"5"]) for p in order) != files:
        raise SystemExit("Some files got lost")
    return done


def main(folder, owners_file, below):
    owners = {}
    with open(owners_file, encoding="utf-8", errors="surrogateescape") as file:
        for line in file:
            who, _, path = line.rstrip("\n").partition("\t")
            owners.setdefault(plain(path), who)
    with open(os.path.join(folder, "manifest.json"), "rb") as file:
        manifest = json.load(file)
    config_name = manifest["config"]["digest"].split(":")[1]
    with open(os.path.join(folder, config_name), "rb") as file:
        config = json.load(file)
    ids, history = config["rootfs"]["diff_ids"], config.get("history") or []
    if len(ids) != len(manifest["layers"]) or len([h for h in history if not h.get("empty_layer")]) not in (0, len(ids)):
        raise SystemExit("This image is not what it says it is")
    new_layers, new_ids, new_history, count = [], [], [], 0
    steps = iter(history or [{} for _ in ids])
    for index, layer in enumerate(manifest["layers"]):
        step = next(steps)
        while step.get("empty_layer"):
            new_history.append(step); step = next(steps)
        path = os.path.join(folder, layer["digest"].split(":")[1])
        if index < below or os.path.getsize(path) < WORTH_IT:
            new_layers.append(layer); new_ids.append(ids[index]); new_history.append(step)
            continue
        if ids[index] != layer["digest"]:
            raise SystemExit("This layer is compressed. Copy it from the container storage of this PC.")
        for part, digest, size in split(path, owners, folder):
            new_layers.append({"mediaType": layer["mediaType"], "digest": "sha256:" + digest, "size": size})
            new_ids.append("sha256:" + digest)
            new_history.append({"created": "1970-01-01T00:00:00Z", "created_by": "split-layers.py: " + part})
            print(f"{size / 1e6:8.1f} MB  {part}")
            count += 1
        os.unlink(path)
    new_history += list(steps)
    config["rootfs"]["diff_ids"], config["history"] = new_ids, new_history
    data = json.dumps(config).encode()
    digest = hashlib.sha256(data).hexdigest()
    with open(os.path.join(folder, digest), "wb") as file:
        file.write(data)
    manifest["config"].update(digest="sha256:" + digest, size=len(data))
    manifest["layers"] = new_layers
    with open(os.path.join(folder, "manifest.json"), "w") as file:
        json.dump(manifest, file)
    print(f"{count} parts, {len(new_layers)} layers in all")


main(sys.argv[1], sys.argv[2], int(sys.argv[3]))
