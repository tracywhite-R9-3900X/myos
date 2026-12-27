import glob, re, sys
for want in sys.argv[1:]:
    for f in glob.glob("/proc/[0-9]*/cmdline"):
        line = open(f, "rb").read().replace(b"\0", b" ").decode(errors="replace")
        if not re.search(want, line) or "parts.py" in line: continue
        sums, name = {}, ""
        try: rows = open(f.replace("cmdline", "smaps")).read().splitlines()
        except OSError: continue
        for r in rows:
            m = re.match(r"[0-9a-f]+-[0-9a-f]+ (\S+) \S+ \S+ \S+ *(.*)", r)
            if m: name = m[2] or "[no name]"; continue
            k, v = r.split(":", 1)
            if k in ("Pss", "Private_Dirty", "Private_Clean"): sums.setdefault(name, {}).setdefault(k, 0); sums[name][k] += int(v.split()[0])
        total = {k: sum(s.get(k, 0) for s in sums.values()) // 1024 for k in ("Pss", "Private_Dirty", "Private_Clean")}
        print("==", line[:70], total)
        for n, s in sorted(sums.items(), key=lambda x: -x[1].get("Private_Dirty", 0))[:12]: print("   dirty %6d clean %6d  %s" % (s.get("Private_Dirty", 0), s.get("Private_Clean", 0), n[-90:]))
