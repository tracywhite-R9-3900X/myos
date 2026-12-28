if true; then # the ISO is older than the page: put it in
    root 'command -v ntfsresize || dnf -y install ntfsprogs 2>&1 | tail -3; touch /usr/share/myos/live/x && echo writable' >>"$out/log.txt" 2>&1
    mkdir -p new; cp live/files/usr/share/myos/live/{room.py,Room.qml,Start.qml,shell.qml,words.txt} system_files/usr/share/myos/welcome/{Slide,LongPage,PushButton}.qml new/
    tar c -C new . | root 'tar x --no-same-owner -C /usr/share/myos/live'
    root 'cat >/usr/share/myos/other-linux.py' <system_files/usr/share/myos/other-linux.py
    root 'cat >/usr/libexec/myos/live-install' <live/files/usr/libexec/myos/live-install
    root 'cat >/usr/libexec/myos/live-language; chmod 755 /usr/libexec/myos/live-language' <live/files/usr/libexec/myos/live-language
    sed -n '/^%post --nochroot$/,/^%end$/p' live/install.sh | sed 's/\\\$/$/g' >new.ks; grep -q "cp -r /run/myos/before" new.ks || { echo "the step is missing in new.ks"; exit 1; }
    root 'cat >/run/new.ks' <new.ks; root 'python3 -' <<'PATCH' >>"$out/log.txt" 2>&1
f = "/usr/share/anaconda/interactive-defaults.ks"
t = open(f).read()
if "%post --nochroot\n" not in t:
    t = t.replace("%post --erroronfail\n", open("/run/new.ks").read() + "%post --erroronfail\n", 1); open(f, "w").write(t)
print(t)
PATCH
    root 'ls -la /usr/share/myos/live; python3 -I /usr/share/myos/live/room.py info; systemctl --user -M live@ restart myos-live-window; sleep 6; systemctl --user -M live@ status myos-live-window --no-pager | tail -20' >>"$out/log.txt" 2>&1
    wait_for 60 window "org.myos.welcome"
fi
