#!/usr/bin/python3 -I
# notes when the login screen and the desktop are really drawn, in seconds since the kernel started
import glob, json, os, socket, subprocess, time
def now(): return time.clock_gettime(time.CLOCK_BOOTTIME)
def read(): return sum(int(l.split()[5]) for l in open('/proc/diskstats') if l.split()[2] in ('vda', 'sda', 'nvme0n1')) // 2048
def layers(path):
    try:
        s = socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(path); s.sendall(b'"Layers"\n')
        d = json.loads(s.makefile().readline()); s.close()
        return [l["namespace"] for l in d["Ok"]["Layers"]]
    except Exception: return []
out = open('/var/speed.txt', 'a', buffering=1)
seen = {}
def note(what):
    if what not in seen: seen[what] = 1; out.write(f"{now():7.2f} s  {read():5d} MB read  {what}\n")
note('--- watching')
end = now() + 150
while now() < end:
    for p in glob.glob('/run/user/*/niri.*.sock'):
        uid = p.split('/')[3]; who = 'desktop' if uid == '1000' else 'login screen'
        note(f'{who}: niri runs')
        for l in layers(p): note(f'{who}: {l}')
    time.sleep(0.1)
