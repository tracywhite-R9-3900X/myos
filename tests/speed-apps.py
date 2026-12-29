#!/usr/bin/python3 -I
# how long until a program shows its window: after the memory was emptied, and again
import json, os, socket, subprocess, sys, time
sock = os.environ['NIRI_SOCKET']
def ask(q):
    s = socket.socket(socket.AF_UNIX); s.settimeout(5); s.connect(sock); s.sendall((json.dumps(q) + '\n').encode()); r = json.loads(s.makefile().readline()); s.close(); return r.get('Ok')
def ids(): return {w['id'] for w in ask('Windows')['Windows']}
def layer(name): return any(name in l['namespace'] for l in ask('Layers')['Layers'])
def opens(cmd, limit=40):
    before = ids(); t = time.time(); ask({'Action': {'Spawn': {'command': cmd}}})
    while time.time() - t < limit:
        new = ids() - before
        if new:
            t = time.time() - t; time.sleep(2.5)
            for i in ids() - before: ask({'Action': {'CloseWindow': {'id': i}}})
            time.sleep(1.5); return t
        time.sleep(0.02)
    return -1
def drop(): subprocess.run('echo tester | sudo -S sh -c "sync; echo 3 >/proc/sys/vm/drop_caches"', shell=True, capture_output=True); time.sleep(1)
apps = {'terminal': ['foot'], 'files': ['thunar'], 'games': ['gtk-launch', 'org.myos.games'], 'updates': ['gtk-launch', 'org.myos.updates'],
        'settings': ['dms', 'ipc', 'call', 'settings', 'open'], 'text editor': ['flatpak', 'run', 'org.gnome.TextEditor'], 'calculator': ['flatpak', 'run', 'org.gnome.Calculator'],
        'firefox': ['flatpak', 'run', 'org.mozilla.firefox'], 'app store': ['flatpak', 'run', 'io.github.kolunmi.Bazaar']}
for name, cmd in apps.items():
    drop(); a = opens(cmd); b = opens(cmd); c = opens(cmd)
    print(f'{name:14} first {a:6.2f}   again {b:6.2f}   {c:6.2f}', flush=True)
for name, cmd, ns in (('app menu', ['launcher', 'toggle'], 'spotlight'), ('quick menu', ['control-center', 'toggle'], 'control-center'), ('power menu', ['powermenu', 'toggle'], 'power')):
    r = []
    for i in range(3):
        old = {l['namespace'] for l in ask('Layers')['Layers']}; t = time.time(); subprocess.run(['dms', 'ipc', 'call', *cmd], capture_output=True); u = time.time() - t
        while time.time() - t < 5 and not ({l['namespace'] for l in ask('Layers')['Layers']} - old): time.sleep(0.01)
        r.append(f'{time.time() - t:.2f} (command {u:.2f})'); new = {l['namespace'] for l in ask('Layers')['Layers']} - old; time.sleep(1.5); subprocess.run(['dms', 'ipc', 'call', *cmd], capture_output=True); time.sleep(1.5)
    print(f'{name:14}', *r, new, flush=True)
