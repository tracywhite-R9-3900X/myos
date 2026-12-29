#!/usr/bin/python3 -I
# warm.py list PLACE  : the files that the programs of the desktop have open right now, one per line, into PLACE
# warm.py read PLACE  : reads them, so that they are in memory
import os, sys, time
if sys.argv[1] == 'list':
    names = {}
    for p in os.listdir('/proc'):
        if not p.isdigit(): continue
        try:
            if os.stat(f'/proc/{p}').st_uid != 1000: continue
            for l in open(f'/proc/{p}/maps'):
                f = l.split(None, 5)
                if len(f) == 6 and f[5].startswith('/'): names.setdefault(f[5].strip(), 0)
        except OSError: pass
    with open(sys.argv[2], 'w') as out:
        for n in names:
            if os.path.isfile(n) and not n.startswith(('/dev', '/memfd', '/home', '/var/home', '/run/user')): out.write(n + '\n')
    total = sum(os.path.getsize(n) for n in names if os.path.isfile(n))
    print(len(names), 'files', total // 1000000, 'MB')
    for n in sorted((n for n in names if os.path.isfile(n)), key=os.path.getsize)[-25:]: print(f'{os.path.getsize(n)/1e6:7.1f} MB {n}')
else:
    t = time.time(); total = 0
    for n in open(sys.argv[2]).read().split('\n'):
        try:
            with open(n, 'rb', buffering=0) as f:
                while b := f.read(1 << 20): total += len(b)
        except OSError: pass
    print(f'{total/1e6:.0f} MB in {time.time()-t:.1f} s')
