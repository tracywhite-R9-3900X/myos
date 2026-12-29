#!/usr/bin/env bash
# Boots the finished OS in a virtual machine and checks one area of it, like a user would.
# Usage: boot-test.sh AREA DISK.qcow2 SSH_KEY NEXT_VERSION_IMAGE
# Areas: old-pc desktop everyday windows apps update rollback auto-update no-3d print easier repair dual-boot bring fresh games look erase full, and nvidia (for the NVIDIA version only). Each gets a fresh copy of the disk.
# Needs: KVM, qemu, xvfb, imagemagick. Writes report.md, logs and pictures to ./results/AREA.
set -uo pipefail

area=$1 disk=$(realpath "$2") key=$3 next_image=$4
declare -A numbers=([old-pc]=1 [desktop]=2 [windows]=3 [apps]=4 [update]=5 [nvidia]=6 [rollback]=7 [auto-update]=8 [no-3d]=9 [print]=10 [easier]=11 [repair]=13 [dual-boot]=15 [bring]=16 [fresh]=17 [games]=18 [look]=19 [erase]=14 [full]=21 [signed]=24 [arch]=25 [everyday]=12 [secure-boot]=22 [nvidia-key]=23 [probe]=20)
number=${numbers[$area]:?unknown area}
port=$((2220 + number)) screen=:$((90 + number))
out=results/$area; mkdir -p "$out"
report="$out/report.md"; failures=0; : >"$report"

note() { printf '| %s | %s |\n' "$1" "$2" | tee -a "$report"; }
check() { # name command...
    local name=$1 start=$SECONDS before; shift
    echo "=== $name" >>"$out/log.txt"; before=$(stat -c %s "$out/log.txt")
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"
    else
        note "$name" "❌ FAIL"; failures=$((failures + 1))
        # Once more on its own, because only the end of a long log can be read later.
        { echo "=== $name"; tail -c "+$((before + 1))" "$out/log.txt" | tail -c 4000; } >>"$out/failed.txt"
    fi
    echo "=== took $((SECONDS - start)) s" >>"$out/log.txt"
}
ssh_opts=(-i "$key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR)
vm() { timeout "${T:-60}" ssh "${ssh_opts[@]}" -p "$port" tester@127.0.0.1 "$@"; }
root() { vm "echo tester | sudo -S -p '' bash -c $(printf %q "$*")"; }
desk() { # run inside the logged-in desktop
    vm "set -a; . <(systemctl --user show-environment | grep -E '^(NIRI_SOCKET|WAYLAND_DISPLAY|DISPLAY)='); set +a; $*"
}
close_all() { desk "niri msg --json windows | jq -r '.[].id' | xargs -r -n1 niri msg action close-window --id"; sleep 1; }
wait_for() { # seconds command...
    local end=$((SECONDS + $1)); shift
    # The last time with its output, to see why.
    until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || { "$@"; return; }; sleep 3; done
}
photo() { # the VM window sits somewhere on a bigger black screen, so cut the black edges off
    import -display "$screen" -window root "$out/$1.png" 2>>"$out/log.txt" && convert "$out/$1.png" -trim +repage "$out/$1.png" 2>>"$out/log.txt" || true
}
save() { local file=$1; shift; "$@" >"$out/$file" 2>&1; }

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
qemu-img create -q -f qcow2 -F qcow2 -b "$disk" "$out/disk.qcow2"
Xvfb "$screen" -screen 0 2080x1300x24 >/dev/null 2>&1 & xvfb=$!
trap 'kill $qemu $xvfb 2>/dev/null; rm -f "$out/sound.wav" "$out/traffic.pcap" "$out/vars.fd" "$out/disk.qcow2" "$out"/*.img' EXIT
qemu=
sleep 2
start_vm() { # extra qemu options...
    DISPLAY=$screen qemu-system-x86_64 -machine q35,accel=kvm -smp 2 -m 4096 "$@" \
        -drive file="$out/disk.qcow2",if=none,id=main,format=qcow2 -device "virtio-blk-pci,drive=main${first:-}" \
        -device "${graphics:-virtio-vga-gl}",xres=1280,yres=800 -display sdl,gl=on \
        -audiodev "${sound:-none},id=sound" -device intel-hda -device hda-duplex,audiodev=sound -usb -device usb-tablet \
        -nic user,id=net,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$port"-:22 \
        -monitor unix:"$out/monitor",server=on,wait=off -qmp unix:"$out/qmp",server=on,wait=off \
        -serial file:"$out/serial.log" >"$out/qemu.log" 2>&1 & qemu=$!
}
monitor() { # tell the virtual PC's hardware something
    python3 -c 'import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(1); s.sendall(sys.argv[2].encode() + b"\n"); time.sleep(1)' "$out/monitor" "$1"
}
power_cut() { monitor system_reset; } # like holding the power button: no warning, no clean shutdown
start_modern_vm() { # extra qemu options...
    start_vm -cpu host "$@" \
        -drive if=pflash,format=raw,readonly=on,file="${firmware:-/usr/share/OVMF/OVMF_CODE_4M.fd}" \
        -drive if=pflash,format=raw,file="$out/vars.fd"
    if ! wait_for 240 vm true; then
        photo boot-failed; note "Starts up" "❌ FAIL"; tail -40 "$out/serial.log" "$out/qemu.log"; exit 1
    fi
    root "echo 'Defaults lecture=never' > /etc/sudoers.d/test" 2>/dev/null
}
start_secure_vm() { # a modern PC with Secure Boot on, as they are sold: it only starts what Microsoft signed
    cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd "$out/vars.fd"
    first=,bootindex=1 firmware=/usr/share/OVMF/OVMF_CODE_4M.ms.fd start_modern_vm -machine smm=on -global ICH9-LPC.disable_s3=1 \
        -global driver=cfi.pflash01,property=secure,value=on "$@"
}
login_ready() { # not just running, but drawn on the screen. Before that, nobody could log in.
    wait_for 90 root 'systemctl is-active greetd && pid=$(pgrep -u greeter -x niri) && s=$(ls /run/user/*/niri.*."$pid".sock) && NIRI_SOCKET=$s niri msg --json layers | jq -e "length > 0"'
}
idle_memory() { # what the task manager calls "used". Measured while nobody is connected, because the connection of this test takes memory too
    # The owner's limits: 750 MB, and 850 MB for the two versions with NVIDIA's driver (decided 2026-12-27).
    memory_limit=750; if root "test -s /usr/share/myos/nvidia-version"; then memory_limit=850; fi
    root "systemd-run --on-active=15 --timer-property=AccuracySec=1s cp /proc/meminfo /run/idle" >>"$out/log.txt" 2>&1
    sleep 22; vm "cat /run/idle" | tee "$out/meminfo.txt" | awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{print int((t-a)/1024)}' >"$out/ram.txt"
}
no_background_downloads() { root "systemctl stop myos-first-boot.timer myos-first-boot.service myos-update-apps.timer myos-update-apps.service" || true; }
keys() { monitor "$(printf 'sendkey %s\n' "$@")"; }
click() { # x y [x y]... : with the mouse, on the 1280x800 screen. With more places it draws a line to them. button=right for that one
    button=${button:-left} python3 - "$out/qmp" "$@" <<'PY'
import json, os, socket, sys, time
s = socket.socket(socket.AF_UNIX); s.settimeout(10); s.connect(sys.argv[1]); f = s.makefile("rw"); f.readline()
def do(what, **more):
    f.write(json.dumps({"execute": what, "arguments": more}) + "\n"); f.flush()
    while "return" not in f.readline(): pass
    time.sleep(0.15)
do("qmp_capabilities")
def move(x, y):
    do("input-send-event", events=[{"type": "abs", "data": {"axis": a, "value": int(int(n) * 32767 / size)}} for a, n, size in (("x", x, 1280), ("y", y, 800))])
def press(down): do("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": os.environ["button"]}}])
places = list(zip(sys.argv[2::2], sys.argv[3::2]))
move(*places[0]); press(True)
for place in places[1:]: move(*place)
press(False)
PY
}
vpn_files() { # folder address : both ends of a VPN with their own keys, made new for every test
    mkdir -p "$1"; local n; local new=(-newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes)
    openssl req -x509 "${new[@]}" -days 9 -subj "/CN=Test" -keyout "$1/ca.key" -out "$1/ca.crt"
    for n in server client; do
        openssl req "${new[@]}" -subj "/CN=$n" -keyout "$1/$n.key" -out "$1/$n.csr"
        openssl x509 -req -in "$1/$n.csr" -CA "$1/ca.crt" -CAkey "$1/ca.key" -CAcreateserial -days 9 -extfile <(printf "keyUsage=digitalSignature\nextendedKeyUsage=${n}Auth\n") -out "$1/$n.crt"
    done
    printf '%s\n' "dev tun" "proto udp" "port 1194" "topology subnet" "server 10.99.0.0 255.255.255.0" "dh none" "ca ca.crt" "cert server.crt" "key server.key" >"$1/server.conf"
    { printf '%s\n' client "dev tun" "proto udp" "remote $2 1194" nobind "remote-cert-tls server"
      for n in ca:ca.crt cert:client.crt key:client.key; do echo "<${n%:*}>"; cat "$1/${n#*:}"; echo "</${n%:*}>"; done; } >"$1/Trabalho.ovpn"
}
log_in() { # skip the password from here on, and the welcome window too, unless this is about the first login
    [[ "${first_login:-}" == yes ]] || vm "mkdir -p ~/.local/state/myos; touch ~/.local/state/myos/welcomed"
    root "printf '\n[initial_session]\ncommand = \"niri-session\"\nuser = \"tester\"\n' >> /etc/greetd/config.toml; rm -f /run/greetd.run; systemctl restart greetd"
    wait_for 90 vm "systemctl --user is-active niri.service" && wait_for 90 vm "systemctl --user is-active dms.service"
}
bright() { # name for the picture, condition, part of the picture, mean or maxima : how bright is that part? 0 black, 1 white
    photo "$1"; local v; v=$(convert "$out/$1.png" -crop "${3:-300x250+900+500}" -colorspace Gray -format "%[fx:${4:-mean}]" info:)
    echo "$1: $v"; awk -v v="$v" "BEGIN {exit !(v $2)}"
}
is_off() { photo screen-off; local h; h=$(identify -format %h "$out/screen-off.png"); echo "$h pixels high"; ((h < 100)); }
window_ids() { desk "niri msg --json windows" | jq -r '.[].id' | sort; }
new_window() { [[ -n "$(comm -13 <(echo "$1") <(window_ids))" ]]; }
opens_window() { # command... : opens a window, which is then closed again
    local before id result=0; before=$(window_ids)
    desk "niri msg action spawn -- $*"
    if wait_for 20 new_window "$before"; then echo "a window opens: $*"; else echo "NOTHING HAPPENS: $*"; result=1; fi
    [[ -z "${then_check:-}" ]] || { sleep 1; "$then_check" || result=1; }
    for id in $(comm -13 <(echo "$before") <(window_ids)); do desk "niri msg action close-window --id $id"; done; sleep 1
    return $result
}
takes_picture() { # command... : this one is not a window. It darkens the screen, and the space bar saves the picture
    local before; before=$(vm "ls -t ~/.local/state/myos/screenshots/ | head -n 1")
    desk "niri msg action spawn -- $*"; sleep 4; keys spc
    if wait_for 10 vm "new=\$(ls -t ~/.local/state/myos/screenshots/ | head -n 1); [ -n \"\$new\" ] && [ \"\$new\" != '$before' ]"; then echo "a picture is taken: $*"; return 0; fi
    echo "NOTHING HAPPENS: $*"; keys esc; return 1
}
opens_quick_menu() { # command... : the menu with Wi-Fi, sound and Bluetooth. It is part of the bar, not a window
    desk "niri msg action spawn -- $*"
    if wait_for 10 desk "dms ipc call control-center status | tee /dev/stderr | grep -x visible"; then echo "the quick menu opens: $*"; else echo "NOTHING HAPPENS: $*"; return 1; fi
    sleep 1; desk "dms ipc call control-center hide"; sleep 1
}
every_entry_opens() {
    local entry result=0
    for entry in $(vm 'grep -L -i -E "^(NoDisplay|Hidden)=true" /usr/share/applications/*.desktop'); do
        if [[ "$entry" == */org.myos.screenshot.desktop ]]; then takes_picture gio launch "$entry" || result=1; continue; fi
        if [[ "$entry" == */org.myos.bluetooth.desktop ]]; then opens_quick_menu gio launch "$entry" || result=1; continue; fi
        opens_window gio launch "$entry" || result=1
    done
    return $result
}
# With sound=wav,path=$out/sound.wav the virtual PC writes down what a person would hear.
sound_now() { stat -c %s "$out/sound.wav"; }
loudest() { # since that moment, from 0 (silence) to 32768
    python3 -c 'import array, sys
f = open(sys.argv[1], "rb"); f.seek(44 + max(0, int(sys.argv[2]) - 44) // 4 * 4); d = f.read()
print(max(map(abs, array.array("h", d[:len(d) // 2 * 2])), default=0))' "$out/sound.wav" "$1"
}
heard() { (($(loudest "$1") > 300)); }
window_open() { desk "niri msg --json windows | jq -e 'any(.app_id // \"\" | test(\"$1\"; \"i\"))'"; }

test_repair() { # "Fix a problem", with things that are really broken
    sound=wav,path=$out/sound.wav
    start_modern_vm
    login_ready; no_background_downloads
    check "Desktop starts for the repair test" log_in
    sleep 10
    gone() { desk "niri msg --json windows | jq -e 'any(.app_id == \"$1\") | not'"; }
    desk "niri msg action spawn -- foot --app-id hangs --fullscreen"; sleep 3; vm "pkill -STOP -f 'app-id [h]angs'"
    keys ctrl-alt-delete
    check "Ctrl+Alt+Delete opens it over a program that hangs" wait_for 20 desk "niri msg --json focused-window | jq -e '.title == \"Fix a problem\"'"
    sleep 4; photo repair-1; keys tab tab ret; sleep 1; photo repair-2
    check "The program that hangs is closed, with only the keyboard" wait_for 20 gone hangs
    sleep 3; keys ctrl-alt-delete; sleep 3; photo repair-3
    check "Pressing it again does not open a second one" desk "niri msg --json windows | jq -e '[.[] | select(.app_id == \"org.myos.welcome\")] | length == 1'"
    check "It says that there is no version to go back to" vm "/usr/libexec/myos/repair info | tee /dev/stderr | grep none"

    # From the session of the person, as the window does it. The network is gone in between, so ask for the answer later.
    repairs() { # what, the right answer, what to break first
        desk "rm -f /tmp/repair.json; niri msg action spawn-sh -- '${3:-true}; /usr/libexec/myos/repair $1 >/tmp/repair.new 2>/tmp/repair.err; mv /tmp/repair.new /tmp/repair.json'"
        [[ -z "${4:-}" ]] || { sleep 3; monitor "$4"; sleep "${5:-0}"; monitor "$6"; }
        wait_for 150 vm "test -s /tmp/repair.json"; vm "cat /tmp/repair.err /tmp/repair.json; jq -e '.result == \"$2\"' /tmp/repair.json"
    }
    # Everything thrown out of the bar, and the dock too. The colours are someone's own.
    desk "dms ipc call settings get barConfigs >/tmp/bar.json; dms ipc call settings get dockConfigs >/tmp/dock.json"
    vm 'systemctl --user stop dms; cd ~/.config/dms; jq --slurpfile bar /tmp/bar.json --slurpfile dock /tmp/dock.json ".barConfigs = \$bar[0] | .dockConfigs = \$dock[0] | .barConfigs[0] += {leftWidgets: [], centerWidgets: [], rightWidgets: []} | .dockConfigs[0].enabled = false | .controlCenterWidgets = [] | .fontScale = 1.1" settings.json >new; mv new settings.json; systemctl --user start dms' >>"$out/log.txt" 2>&1
    sleep 12; photo repair-3b-empty-bar
    check "A bar and a dock that someone emptied come back" repairs bars "done"
    sleep 12; photo repair-3c-bar-is-back
    check "With all that was in them, and nothing else is changed" desk "for part in barConfigs controlCenterWidgets dockConfigs fontScale; do dms ipc call settings get \$part; done | jq -sc '[(.[0][0].rightWidgets | length), (.[1] | length), .[2][0].enabled, .[3]]' | tee /dev/stderr | grep -E '^\[5,[1-9][0-9]*,(true|null),1.1\]$' && systemctl --user is-active dms.service"
    check "Only what someone changed is written down, so better settings in an update arrive" vm "cat ~/.config/dms/settings.json; jq -e '.fontScale == 1.1 and (has(\"barConfigs\") or has(\"customThemeFile\") | not)' ~/.config/dms/settings.json"
    # A drive that fills up or a power cut can leave half a file.
    vm 'systemctl --user stop dms; echo "{\"fontScale\": 1." >~/.config/dms/settings.json; systemctl --user start dms' >>"$out/log.txt" 2>&1; sleep 12; photo repair-3d-damaged-file
    check "With a damaged settings file it is still our desktop" desk "ls ~/.config/dms/settings.json.broken && dms ipc call settings get customThemeFile | tee /dev/stderr | grep /usr/share/myos/look && dms ipc call settings get powerMenuActions | tee /dev/stderr | grep poweroff"
    desk "dms ipc call settings set fontScale 1.2" >>"$out/log.txt"
    check "And what someone changes after that is written down again" wait_for 10 vm "jq -e '.fontScale == 1.2' ~/.config/dms/settings.json"
    before=$(sound_now)
    check "The sound comes back" repairs sound played "wpctl set-mute @DEFAULT_AUDIO_SINK@ 1; systemctl --user stop wireplumber"
    check "The test can be heard" heard "$before"
    before=$(sound_now)
    check "Another speaker can be chosen" repairs "sound-to $(vm "jq -r '.outputs[0].id' /tmp/repair.json")" played
    check "The test can be heard there" heard "$before"
    check "It notices that the internet works" repairs internet works
    check "Internet that was switched off comes back, without a password" repairs internet back "nmcli networking off; sleep 2"
    # Not "connected (externally)": then nobody renews the address, and the internet stops hours later.
    check "The connection is a normal one after that" vm "LC_ALL=C nmcli -t -f TYPE,STATE device | tee /dev/stderr | grep -x ethernet:connected"
    check "It notices a cable that is not in" repairs internet nohardware "sleep 8" "set_link net off" 80 "set_link net on"
    wait_for 60 vm true
    root "ip rule add to 10.0.2.3 prohibit"
    check "It notices a router without internet" repairs internet router
    save router.txt root "nmcli device; ip rule; ip -4 route; journalctl -b -u NetworkManager -n 80 --no-pager -o short-monotonic"
    root "ip rule del to 10.0.2.3 prohibit"
    check "It notices that there is no Bluetooth" repairs bluetooth none
    check "Only these two can be started without a password" vm "! systemctl start --no-ask-password myos-repair@else.service && ! systemctl restart --no-ask-password NetworkManager.service"
    keys tab ret; sleep 4; photo repair-4
    save repair.txt root "journalctl -b -u 'myos-repair@*' -u NetworkManager --no-pager | tail -80"

    close_all; first=$(vm "systemctl --user show dms.service -P MainPID"); vm "systemctl --user kill --signal=SEGV dms.service"
    new_bar() { vm "test \$(systemctl --user show dms.service -P MainPID) -gt 0 && test \$(systemctl --user show dms.service -P MainPID) != $first && systemctl --user is-active dms.service"; }
    check "After one crash the bar comes back by itself" wait_for 30 new_bar
    sleep 20; photo repair-4b-one-crash
    check "And then no help opens, because nobody needs it" vm "systemctl --user show myos-desktop-failed.service -P ExecMainStartTimestampMonotonic | tee /dev/stderr | grep -v '^0$' && ! test -e /run/user/\$(id -u)/myos-desktop-failed"
    close_all; vm "mkdir -p ~/.config/systemd/user/dms.service.d; printf '[Service]\nExecStart=\nExecStart=/usr/bin/false\n' >~/.config/systemd/user/dms.service.d/broken.conf; systemctl --user daemon-reload; systemctl --user restart --no-block dms.service"
    check "When the bar crashes again and again, help opens by itself" wait_for 60 window_open "org.myos.welcome"
    sleep 5; photo repair-5-no-bar
    vm "rm -r ~/.config/systemd/user/dms.service.d; systemctl --user daemon-reload"; keys tab ret
    check "Its first button starts the bar again" wait_for 60 vm "systemctl --user is-active dms.service"
    sleep 10; photo repair-6-bar-again
    save no-bar.txt vm "journalctl --user -b -u dms -u myos-desktop-failed --no-pager | tail -60"

    # A program with much memory crashes, like a big game.
    vm "python3 -c 'import os; much = os.urandom(1000000) * 1600; os.abort()'" >>"$out/log.txt" 2>&1
    check "The crash of a big program does not fill the drive" wait_for 60 root "coredumpctl info --no-pager -1 python3 | tee /dev/stderr | grep -i 'truncated' && ls -la /var/lib/systemd/coredump"
    root "coredumpctl list --no-pager --no-legend -q -1 python3 | awk '{print \$5}'" >"$out/crashed-on-purpose"
}
test_easier() { # the page "Easier to see and use", with only the keyboard
    sound=wav,path=$out/sound.wav # writes down what a person would hear
    start_modern_vm
    login_ready; no_background_downloads
    root "localectl set-x11-keymap pt"
    check "Desktop starts for the easy-to-use test" log_in
    sleep 15
    easier() { [[ "$(desk "/usr/libexec/myos/easier info" | jq -c "$1")" == true ]]; }
    layer() { desk "niri msg --json layers | jq -e 'any(.namespace == \"$1\")'"; }
    no_layer() { desk "niri msg --json layers | jq -e 'any(.namespace == \"$1\") | not'"; }
    check "Nothing of it is on by itself" easier '.text == 1 and ([.contrast, .calm, .keyboard, .reader] | any | not)'
    mark=$(sound_now); desk "notify-send Test 'You have a message'"
    check "A message makes a sound" wait_for 10 heard "$mark"
    sleep 3; mark=$(sound_now); keys volumeup
    check "The volume keys make a sound" wait_for 10 heard "$mark"
    check "No keyboard on the screen, no reading aloud by itself" vm '! pgrep -a "wvkbd|orca|speech-disp"'
    desk "niri msg action spawn -- gtk-launch org.myos.easier"
    check "Its page opens" wait_for 20 window_open "org.myos.welcome"
    sleep 4; photo page; keys down tab tab ret
    check "Bigger text: for the desktop and for apps" wait_for 15 desk "gsettings get org.gnome.desktop.interface text-scaling-factor | grep -x 1.5 && dms ipc call settings get fontScale | grep -x 1.5"
    keys tab spc
    check "Clearer contrast" wait_for 15 easier .contrast
    check "Older apps stay dark then too" vm "grep -x gtk-application-prefer-dark-theme=1 ~/.config/gtk-3.0/settings.ini && grep -q HighContrastInverse /usr/share/themes/HighContrast/gtk-3.0/gtk-dark.css"
    keys tab spc
    check "Less movement: for the desktop and for apps" wait_for 15 desk "dms ipc call settings get reduceMotion | grep -x true && gsettings get org.gnome.desktop.interface enable-animations | grep -x false"
    keys tab spc
    check "A keyboard appears on the screen" wait_for 20 layer wvkbd
    sleep 3; photo keyboard
    # The same as always, but it also writes down what it says.
    vm 'mkdir -p $XDG_RUNTIME_DIR/systemd/user/myos-screen-reader.service.d; printf "[Service]\nExecStart=\nExecStart=/usr/bin/orca --debug-file=%%h/orca.log\n" >$XDG_RUNTIME_DIR/systemd/user/myos-screen-reader.service.d/log.conf; systemctl --user daemon-reload'
    mark=$(sound_now); keys tab spc
    check "Reading aloud starts" wait_for 40 vm 'systemctl --user is-active myos-screen-reader.service && pgrep -a orca && pgrep -a sd_espeak'
    check "A voice can be heard" wait_for 30 heard "$mark"
    sleep 8; mark=$(sound_now); keys shift-tab; sleep 5; echo "our page: $(loudest "$mark")" >"$out/voice.txt"
    desk "niri msg action close-window; niri msg action spawn -- thunar"; sleep 10; photo bigger-files
    # One key a second, like a person. Orca skips announcements that come less than 0.1 seconds apart.
    mark=$(sound_now); for _ in 1 2 3; do keys down; sleep 1; done
    check "It reads the file manager" wait_for 10 heard "$mark"
    echo "files: $(loudest "$mark")" >>"$out/voice.txt"; sleep 4
    keys meta_l-spc; sleep 4; mark=$(sound_now); keys f i; sleep 5; echo "app menu: $(loudest "$mark")" >>"$out/voice.txt"; photo bigger-menu; keys esc
    save easier.txt vm "/usr/libexec/myos/easier info; systemctl --user status 'myos-screen-*' --no-pager; journalctl --user -b --no-pager | grep -i -E 'orca|speech|wvkbd|easier|welcome' | tail -40; cat ~/.config/niri/dms/animations.kdl"
    check "Reading aloud keeps running" vm "systemctl --user show -P NRestarts myos-screen-reader.service myos-screen-keyboard.service | grep . | sort -u | grep -x 0"
    keys meta_l-ctrl-ret
    check "The shortcut stops the voice, and quickly" wait_for 8 vm '! pgrep -a "orca|speech-disp|sd_espeak"'
    # Only now: Orca writes its log in big pieces, so the end is missing while it runs.
    save voice-log.txt vm "grep -E 'SPEECH OUTPUT|active-descendant|Ignoring' ~/orca.log | cut -c1-200 | tail -80"
    check "It says the names of the files" vm "grep 'SPEECH OUTPUT' ~/orca.log | tee /dev/stderr | grep -E 'Documents|Downloads|Music'"

    desk "niri msg action close-window"; sleep 2
    check "The keyboard goes away when there is nothing to type in" wait_for 10 no_layer wvkbd
    desk "niri msg action spawn -- foot sh -c 'stty -icanon; cat >~/typed'"
    check "It comes by itself at a place to type" wait_for 15 layer wvkbd
    sleep 2; photo keyboard-text
    click 219 675; click 394 675; click 442 725; sleep 1 # a d c
    keys semicolon; sleep 1; photo keyboard-typed # on the real keyboard, set to Portuguese
    save typed.txt vm "od -c ~/typed"
    check "Clicking its keys types, and the real keyboard stays Portuguese" vm '[ "$(cat ~/typed)" = adcç ]'
    keys meta_l-ctrl-o
    check "The shortcut puts the keyboard away" wait_for 15 vm '! pgrep -a wvkbd'
    keys meta_l-ctrl-o
    check "And brings it back" wait_for 15 layer wvkbd
    keys meta_l-ctrl-o; sleep 3
    desk "for x in contrast calm reader; do /usr/libexec/myos/easier set \$x off; done; /usr/libexec/myos/easier set text 1" >>"$out/log.txt" 2>&1
    check "All of it can be switched off again" easier '.text == 1 and ([.contrast, .calm, .keyboard, .reader] | any | not)'
    desk "dms ipc call lock lock"; sleep 5; keys shift; sleep 2; photo locked # has a keyboard of its own
}

test_old_pc() { # BIOS mode and a 2008-era processor, like a Xeon X3460
    tests/pretend-windows.sh old-drive "$out/windows.img"; tests/pretend-linux.sh old "$out/linux.img" 2G 1500M
    tests/pretend-linux.sh limine "$out/limine.img" 2G 1500M
    # The BIOS has to start our drive first, as after installing next to Windows.
    first=,bootindex=1 start_vm -cpu Nehalem -drive "file=$out/windows.img,if=ide,format=raw" -drive "file=$out/linux.img,if=ide,format=raw" -drive "file=$out/limine.img,if=ide,format=raw"
    check "Starts on an old PC (BIOS mode)" wait_for 240 vm "test ! -d /sys/firmware/efi"
    check "Login screen works on an old PC" login_ready
    no_background_downloads
    sleep 8; photo password
    # The way a person does it: with one user on the PC, only the password is asked. It is "tester".
    keys t e s t e r ret
    check "Typing the password opens the desktop on an old PC" wait_for 90 vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service"
    sleep 15; photo old-pc
    check "Windows is in the start menu of an old PC" root 'journalctl -b -u myos-windows-start --no-pager; cat /boot/grub2/custom.cfg; grep -q "chainloader +1" /boot/grub2/custom.cfg'
    pick_windows
    check "Windows starts from there" wait_for 60 windows_started 1
    power_cut; wait_for 240 vm true
    check "The other Linux is in the start menu of an old PC, with its name" root 'grep -F "menuentry \"Arch Linux\"" /boot/grub2/custom.cfg'
    check "Looking for it did not change its drive" other_linux_untouched
    pick_line end up up
    check "The other Linux starts from the start menu of an old PC, with its own settings" wait_for 60 linux_started 1
    power_cut; wait_for 240 vm true
    pick_linux # the one before Windows
    check "So does one that has Limine instead of GRUB" wait_for 90 linux_started 2
    photo limine; grep -a -n "PRETEND\|its-own\|^error" "$out/serial.log" >>"$out/log.txt"; tail -c 2500 "$out/serial.log" >>"$out/log.txt"
    power_cut; wait_for 240 vm true
    root "systemctl start --no-block myos-restart-to@windows" >>"$out/log.txt" 2>&1
    check "Restart to Windows works on an old PC" wait_for 120 windows_started 2
    power_cut
    check "The time after that, our own system starts again on an old PC" wait_for 240 vm true
    root "systemctl start --no-block myos-restart-to@linux-1" >>"$out/log.txt" 2>&1
    check "Restart to the other Linux works on an old PC" wait_for 120 linux_started 3
    power_cut
    check "After that, our own system starts again too" wait_for 240 vm true
}

windows_started() { [ "$(grep -ac "PRETEND WINDOWS HAS STARTED" "$out/serial.log")" = "$1" ]; }
menu_on_screen() { # white letters on black, and one line that is light all the way: the chosen one, with dark letters in it
    photo now
    [[ "$(convert "$out/now.png" -colorspace Gray -format '%[fx:int(100*mean)]' info: 2>/dev/null || echo 99)" -lt 12 ]] &&
        convert "$out/now.png" -colorspace Gray -resize '20x60!' -threshold 30% txt:- 2>/dev/null |
        awk -F'[,:]' '/#FFFFFF|gray\(255\)|white/ {n[$2]++} END {for (line in n) if (n[line] >= 18) found = 1; exit !found}'
}
linux_started() { [ "$(grep -ac "PRETEND LINUX HAS STARTED" "$out/serial.log")" = "$1" ]; }
pick_windows() { pick_line end; } # the last line
pick_linux() { pick_line end up; } # the one before that
pick_line() { # restart, and choose a line of the start menu the way a person does: see it, press a key, look, press Enter
    root "systemctl reboot" >>"$out/log.txt" 2>&1
    local i
    for ((i = 0; i < 300; i++)); do if menu_on_screen; then break; fi; sleep 0.2; done
    keys "$@"; sleep 8 # longer than the menu waits when nobody presses a key
    photo start-menu; keys ret
}

other_linux_untouched() { root 'cat /sys/block/$(lsblk -no PKNAME /dev/disk/by-label/arch)/stat | tee /dev/stderr | awk "{exit \$5 != 0}"'; }

test_dual_boot() { # Windows and another Linux, each on a drive of its own in the same PC
    tests/pretend-windows.sh drive "$out/windows.img"; tests/pretend-linux.sh modern "$out/linux.img" 2G 1500M
    first=,bootindex=1 start_modern_vm -drive "file=$out/windows.img,if=virtio,format=raw" -drive "file=$out/linux.img,if=virtio,format=raw"
    login_ready; no_background_downloads
    check "Windows is in the start menu" root 'journalctl -b -u myos-windows-start --no-pager; cat /run/myos/windows /boot/grub2/custom.cfg; grep -q /EFI/Microsoft/Boot/bootmgfw.efi /boot/grub2/custom.cfg'
    check "Looking for it did not change that drive" root 'cat /sys/block/$(lsblk -no PKNAME "$(cat /run/myos/windows)")/stat | tee /dev/stderr | awk "{exit \$5 != 0}"'
    check "The other Linux is in the start menu, with its name" root 'grep -F "menuentry \"Arch Linux\"" /boot/grub2/custom.cfg'
    check "Looking for it did not change that drive either" other_linux_untouched
    check "Desktop starts next to Windows" log_in
    check "The app menu can restart to Windows, and to the other Linux" vm 'cd ~/.local/share/applications; cat myos-restart-to-*.desktop; grep -x "Name=Restart to Windows" myos-restart-to-windows.desktop && grep -x "Name=Restart to Arch Linux" myos-restart-to-linux-1.desktop'
    desk "niri msg action spawn -- /usr/libexec/myos/windows-start ask windows"; sleep 5; photo ask
    check "It asks first" bash -c "! grep -aq 'PRETEND WINDOWS' $out/serial.log"
    click 1055 176
    check "Then Windows starts" wait_for 90 windows_started 1
    power_cut
    check "The time after that, our own system starts again" wait_for 240 vm true
    pick_windows
    check "Windows also starts from the start menu" wait_for 60 windows_started 2
    power_cut
    check "Without a choice, our own system starts" wait_for 240 vm true
    pick_linux
    check "The other Linux starts from the start menu, with its own settings" wait_for 60 linux_started 1
    power_cut
    check "After the other Linux, our own system starts again" wait_for 240 vm true
    check "Desktop starts again" wait_for 90 vm "systemctl --user is-active dms.service"; sleep 10
    desk "niri msg action spawn -- /usr/libexec/myos/windows-start ask linux-1"; sleep 6; photo ask-linux
    click 1055 176
    check "The app menu starts the other Linux too, without a password" wait_for 90 linux_started 2
    power_cut
    check "Only once: the time after that, our own system starts" wait_for 240 vm true
    # Someone removes that drive, or Windows.
    root 'mkdir -p /mnt/w; mount "$(cat /run/myos/windows)" /mnt/w; rm -r /mnt/w/EFI/Microsoft; umount /mnt/w; systemctl restart myos-windows-start' >>"$out/log.txt" 2>&1
    check "Without Windows, it leaves the start menu, and the other Linux stays" root '! ls /run/myos/windows && ! grep -i bootmgfw /boot/grub2/custom.cfg && grep "Arch Linux" /boot/grub2/custom.cfg'
    root 'mount -o subvol=@ /dev/disk/by-label/arch /mnt/w; rm /mnt/w/usr/lib/os-release; umount /mnt/w; systemctl restart myos-windows-start' >>"$out/log.txt" 2>&1
    check "Without both, nothing is left in the start menu" root '! ls /boot/grub2/custom.cfg'
}

test_secure_boot() { # another Linux that is signed too is on a second drive
    tests/pretend-linux.sh signed "$out/linux.img" 2G 1500M >>"$out/log.txt" 2>&1
    start_secure_vm -drive "file=$out/linux.img,if=virtio,format=raw"
    check "It starts with Secure Boot, and Secure Boot is really on" root 'od -An -t u1 -j 4 /sys/firmware/efi/efivars/SecureBoot-* | tee /dev/stderr | grep -w 1 && grep -F "[integrity]" /sys/kernel/security/lockdown'
    check "The PC would refuse a driver that nobody signed" root 'd=$(mktemp -d); f=$(modinfo -n dummy); xz -dc "$f" >"$d/dummy.ko" 2>/dev/null || zstd -qdc "$f" >"$d/dummy.ko"; strip -g "$d/dummy.ko" 2>/dev/null || truncate -s -40 "$d/dummy.ko"
        ls -la "$d"; ! insmod "$d/dummy.ko" && modprobe dummy && rmmod dummy'
    check "Login screen works with Secure Boot" login_ready
    no_background_downloads; keys t e s t e r ret
    check "Typing the password opens the desktop with Secure Boot" wait_for 90 vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service"
    check "Nothing failed to start with Secure Boot" root 'f=$(systemctl --failed --no-legend --plain); echo "$f"; [ -z "$f" ]'
    check "The other Linux is in the start menu, with its name" root 'cat /boot/grub2/custom.cfg; grep -F "menuentry \"Ubuntu 26.04 LTS\"" /boot/grub2/custom.cfg'
    pick_line end
    check "Another Linux that is signed starts from the start menu" wait_for 60 linux_started 1
    photo other-linux; power_cut
    check "The time after that, our own system starts again with Secure Boot" wait_for 240 vm true
}

test_bring() { # someone comes from Windows, and its drive is still in the PC
    tests/pretend-windows.sh drive "$out/windows.img"
    start_modern_vm -drive "file=$out/windows.img,if=virtio,format=raw"
    login_ready
    root "localectl set-locale LANG=pt_PT.UTF-8" # folders have other names then
    check "Desktop starts next to a drive from Windows" log_in
    check "Firefox is there for the bookmarks" wait_for 600 vm "test -e /var/lib/myos/first-boot-done"
    vm 'mkdir -p "$(xdg-user-dir DOCUMENTS)"; echo mine >"$(xdg-user-dir DOCUMENTS)/already here.txt"'
    desk "niri msg action spawn -- gtk-launch org.myos.bring"
    check "The window for bringing files over opens" wait_for 20 window_open "org.myos.welcome"
    sleep 5; photo bring-1-drives; keys down ret
    sleep 4; photo bring-2-password; keys t e s t e r ret
    sleep 6; photo bring-3-what; keys shift-tab; sleep 1; photo bring-4-ready; keys ret
    sleep 1; photo bring-5-copying
    bring() { [[ "$(vm "python3 -I /usr/share/myos/bring-files.py state" | tee /dev/stderr | jq -r .state)" == "done" ]]; }
    check "Files and bookmarks come over" wait_for 200 bring
    sleep 2; photo bring-6-done
    save bring.txt vm 'python3 -I /usr/share/myos/bring-files.py state; find ~ -path ~/.var -prune -o -type f -not -path "*/.*" -printf "%P %s %TF\n"; cat ~/Files*; journalctl --user -b -u myos-bring-files --no-pager | tail -20; cat ~/.var/app/org.mozilla.firefox/*/mozilla/firefox/*/bookmarks.html ~/.var/app/org.mozilla.firefox/.mozilla/firefox/*/bookmarks.html'
    check "They are in the folders with the right name, also in Portuguese" vm 'cd "$(xdg-user-dir DOCUMENTS)" && grep -q "Dear bank" "letter to the bank.txt" && grep -q Olá "Férias/programa ção.txt" && [ "$(stat -c %s "$(xdg-user-dir PICTURES)/2020/beach.jpg")" = 3000000 ] && [ ! -e desktop.ini ]'
    check "A file that was here already is not replaced" vm 'cd "$(xdg-user-dir DOCUMENTS)" && cat already*; [ "$(cat "already here.txt")" = mine ] && grep -q "from Windows" "already here (from Windows).txt"'
    check "Nothing is written to the drive from Windows" root 'awk "{print; exit \$5 != 0}" "/sys/block/$(lsblk -rno PKNAME,FSTYPE | awk "\$2 == \"ntfs\" {print \$1}")/stat"'
    check "The drive is closed again afterwards" vm 'journalctl -b --no-pager | grep -i -E "ntfs|udisks" | tail -n 20; ! findmnt -t fuseblk,ntfs,ntfs3 | grep .'
    desk "niri msg action close-window; niri msg action spawn -- flatpak run org.mozilla.firefox"
    in_firefox() { vm 'f=$(ls -t ~/.var/app/org.mozilla.firefox/*/mozilla/firefox/*/places.sqlite ~/.var/app/org.mozilla.firefox/.mozilla/firefox/*/places.sqlite 2>/dev/null | head -n 1); cp "$f" /tmp/p.sqlite; cp "$f-wal" /tmp/p.sqlite-wal; python3 -c "import sqlite3; print(*sqlite3.connect(\"/tmp/p.sqlite\").execute(\"SELECT p.url, b.title FROM moz_bookmarks b JOIN moz_places p ON p.id = b.fk\"), sep=\"\n\")"' | tee /dev/stderr | grep -c -E 'news.example|mail.example|recipes.example|games.example' | grep -x 4; }
    check "The bookmarks are in Firefox" wait_for 60 in_firefox
    sleep 5; photo bring-7-firefox
    desk "flatpak kill org.mozilla.firefox"; sleep 3; desk "niri msg action spawn -- flatpak run org.mozilla.firefox"; sleep 20
    check "They stay there, and come only once" in_firefox
}

test_fresh() { # someone broke things and does not know what
    start_modern_vm
    login_ready
    check "Desktop starts before the fresh start" log_in
    check "The apps are there before the fresh start" wait_for 600 vm "test -e /var/lib/myos/first-boot-done"
    root "nmcli connection add type wifi con-name Home ssid Home wifi-sec.key-mgmt wpa-psk wifi-sec.psk 12345678; localectl set-keymap pt
        echo 'kernel.printk = 1' >/etc/sysctl.d/99-broken.conf; sed -i '/^hosts:/s/ dns//' /etc/nsswitch.conf; rm /etc/greetd/config.toml; systemctl disable cups.socket" >>"$out/log.txt" 2>&1
    vm 'echo "layout { gaps 60; }" >>~/.config/niri/user.kdl; echo broken >~/.config/dms/settings.json; echo mine >~/Documents/mine.txt; echo key >~/.ssh-key; mkdir -p ~/.var/app/org.example.Game; echo 100 >~/.var/app/org.example.Game/score'
    desk "niri msg action spawn -- gtk-launch org.myos.fresh"
    check "The window for a fresh start opens" wait_for 20 window_open "org.myos.welcome"
    sleep 3; photo fresh-1; keys shift-tab ret
    sleep 4; photo fresh-2-password; keys t e s t e r ret
    restarted() { [ "$(vm "journalctl --list-boots -q | wc -l")" = "$1" ]; }
    check "It restarts and is like new" wait_for 300 restarted 3
    login_ready; photo fresh-3-login
    save fresh.txt vm "journalctl -b -1 -u myos-fresh-start --no-pager; find ~/Old*"
    check "What was broken in the system is whole again" root 'grep "^hosts:.* dns" /etc/nsswitch.conf && ls /etc/greetd/config.toml && systemctl is-enabled cups.socket && [ ! -e /etc/sysctl.d/99-broken.conf ]'
    check "The PC still knows where /boot is, and updates can come" root 'findmnt /boot && findmnt /boot/efi && systemctl cat boot.mount && bootc status && [ -z "$(systemctl --failed --no-legend --plain)" ]'
    check "The old settings of the system are kept" root 'find /var/lib/myos/old-settings | grep 99-broken.conf && find /var/lib/myos/old-settings | grep nsswitch'
    check "Wi-Fi and keyboard stay" root 'nmcli -t -f NAME connection | grep -x Home && localectl | grep "Keymap: pt"'
    check "The files have the right labels" root '! restorecon -Rnv /etc | grep .'
    check "The same password opens the desktop" log_in
    sleep 6; photo fresh-4-desktop
    check "The desktop is like new" vm '! grep -s "gaps 60" ~/.config/niri/user.kdl; ! grep -x broken ~/.config/dms/settings.json && grep "gaps 60" ~/Old*/config/niri/user.kdl'
    check "Files and what apps saved stay" vm 'grep mine ~/Documents/mine.txt && grep key ~/.ssh-key && grep 100 ~/.var/app/org.example.Game/score && flatpak info org.mozilla.firefox'
    # Now with the apps. The window only passes on another word for that.
    T=300 root "flatpak uninstall -y --noninteractive org.mozilla.firefox; flatpak install -y --noninteractive flathub org.gnome.Mines" >>"$out/log.txt" 2>&1
    root "echo 'kernel.printk = 2' >/etc/sysctl.d/98-mine.conf; mkdir -m 750 /etc/my-tool; echo mine >/etc/my-tool/conf; rm /etc/GREP_COLORS" >>"$out/log.txt" 2>&1
    vm 'echo "layout { gaps 44; }" >~/.config/niri/user.kdl'
    root "PKEXEC_UID=1000 /usr/libexec/myos/fresh-start ask apps" >>"$out/log.txt" 2>&1
    check "It restarts, with the apps like new" wait_for 300 restarted 5
    login_ready
    save fresh-apps.txt vm "journalctl -b -1 -u myos-fresh-start --no-pager; find ~/Old* -maxdepth 4; flatpak list"
    check "An added app is gone" vm '! flatpak info org.gnome.Mines'
    check "What apps saved is in the old settings" vm 'grep 100 ~/Old*/var/app/org.example.Game/score && grep mine ~/Documents/mine.txt && grep key ~/.ssh-key'
    check "The desktop starts after that" log_in
    check "Firefox comes back" wait_for 300 vm 'flatpak info org.mozilla.firefox'
    sleep 5; photo fresh-5-after
    check "Settings from before the fresh start are gone for now" vm '! ls /etc/my-tool && ls /etc/GREP_COLORS && ! grep -s "gaps 44" ~/.config/niri/user.kdl'
    # It was better before.
    vm 'echo "layout { gaps 22; }" >~/.config/niri/user.kdl; mkdir -p ~/.var/app/org.example.New; echo 7 >~/.var/app/org.example.New/score'
    desk "niri msg action spawn -- gtk-launch org.myos.fresh"; wait_for 20 window_open "org.myos.welcome"; sleep 4; photo fresh-6-undo
    keys tab ret; sleep 4; photo fresh-7-password; keys t e s t e r ret
    check "The window can undo it, after a restart" wait_for 300 restarted 7
    # Going in without the password was a setting too, so it is back.
    check "The desktop is back" wait_for 120 vm "systemctl --user is-active dms.service"; sleep 15; photo fresh-8-back
    save fresh-undo.txt vm "journalctl -b -1 -u myos-fresh-start --no-pager; find ~/Old* -maxdepth 4; ls -la /etc/my-tool ~/.config; journalctl -b -u myos-first-boot --no-pager | tail"
    check "The old settings of the person are back" vm 'grep "gaps 44" ~/.config/niri/user.kdl && grep 100 ~/.var/app/org.example.Game/score'
    check "What was new in between is not lost" vm 'grep 7 ~/.var/app/org.example.New/score && grep "gaps 22" ~/Old*/config/niri/user.kdl && grep mine ~/Documents/mine.txt'
    check "The old settings of the system are back, with their rights" root 'grep "printk = 2" /etc/sysctl.d/98-mine.conf && [ "$(stat -c %a /etc/my-tool)" = 750 ] && grep mine /etc/my-tool/conf && [ ! -e /etc/GREP_COLORS ] && ! restorecon -Rnv /etc | grep .'
    check "It is offered only once" vm '/usr/libexec/myos/fresh-start info | tee /dev/stderr | jq -e ".undo == \"\""'
    check "The app that was removed comes back by itself" wait_for 400 vm 'flatpak info org.gnome.Mines && ! ls /var/lib/myos/apps-again'
}

test_games() { # Steam with one click, what happens while a game runs, and the drive where Windows keeps its games
    truncate -s 7G "$out/drive.img"
    printf 'label: gpt\nsize=6500M, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7\ntype=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7\n' | sfdisk -q "$out/drive.img"
    loop=$(sudo losetup -Pf --show "$out/drive.img")
    { sudo mkfs.ntfs -Q -q -L "My Games" "${loop}p1"; sleep 2; sudo mkfs.ntfs -Q -q -L Windows "${loop}p2"; } >>"$out/log.txt" 2>&1; sudo losetup -d "$loop"
    start_modern_vm -drive "file=$out/drive.img,if=virtio,format=raw"
    login_ready; no_background_downloads
    check "Desktop starts for the games test" log_in
    desk "niri msg action spawn -- gtk-launch org.myos.games"
    check "The window for games opens" wait_for 20 window_open "org.myos.welcome"
    sleep 4; photo games-1; keys down; sleep 1; keys spc; sleep 5; photo games-2-installing
    check "Steam installs with one click" wait_for 900 vm "flatpak info com.valvesoftware.Steam"
    sleep 8; photo games-3-ready
    save games.txt vm '/usr/libexec/myos/games info; journalctl --user -b --no-pager -u "myos-get-*" -u "myos-game-mode*" | tail -40'
    check "The window knows that it is there" vm '/usr/libexec/myos/games info | tee /dev/stderr | jq -e ".steam == \"yes\" and .mode"'
    # Asked inside the app, not read from a list: is a file on another drive there? The folder itself always is, then empty.
    vm 'cat >/tmp/drives.sh' <<'END'
other() { flatpak run --command=ls com.valvesoftware.Steam /run/media/a-game 2>/dev/null; }
says() { /usr/libexec/myos/games info | jq -e ".drives == $1"; }
set -x
other && says true && /usr/libexec/myos/games drives off && ! other && says false && /usr/libexec/myos/games drives on && other && says true
END
    root "mkdir -p /run/media/a-game" >/dev/null 2>&1
    check "The switch for other drives says what is true for Steam, and works" vm 'bash /tmp/drives.sh'
    # A program that draws with Vulkan, as games do, started inside Steam's box.
    vm 'cat >/tmp/vkcube; chmod 755 /tmp/vkcube' <"$(command -v vkcube)"
    cube() { desk "niri msg action spawn -- flatpak run --filesystem=/tmp/vkcube:ro --command=/tmp/vkcube com.valvesoftware.Steam"; wait_for 30 vm 'pgrep -x vkcube'; sleep 6; }
    numbers() { vm 'grep -c MangoHud "/proc/$(pgrep -x vkcube)/maps"' | tee /dev/stderr | grep -v '^0'; }
    fps_is() { vm "/usr/libexec/myos/games info | tee /dev/stderr | jq -e '.fps == $1'"; }
    cube; photo games-3b-without
    check "Nothing in the corner of a game without asking" bash -c "$(declare -f vm numbers); $(declare -p ssh_opts port); ! numbers"
    vm 'pkill -x vkcube'; close_all; desk "niri msg action spawn -- gtk-launch org.myos.games"; wait_for 20 window_open "org.myos.welcome"; sleep 4
    keys down down down down spc; sleep 1; photo games-3c-fps
    check "One click shows FPS in games" wait_for 120 fps_is true
    cube; photo games-3d-with
    check "The numbers are in the game" numbers
    save games-fps.txt vm 'cat ~/.local/share/flatpak/overrides/com.valvesoftware.Steam; flatpak list --all | grep -i mango; journalctl --user -b --no-pager | grep -i mango | tail'
    vm 'pkill -x vkcube'
    # A new version of Steam can want another version of it.
    check "After updates it still fits the app" root 'HOME=/root /usr/libexec/myos/games fps keep'
    vm "/usr/libexec/myos/games fps off"
    check "And off again, without a trace in the settings of the other switch" bash -c "$(declare -f vm fps_is); $(declare -p ssh_opts port); fps_is false && vm '! grep -s MANGOHUD ~/.local/share/flatpak/overrides/com.valvesoftware.Steam && /usr/libexec/myos/games info | jq -e .drives'"
    desk "niri msg action close-window"
    dms() { desk "dms ipc call $*"; }
    quiet() { [[ "$(dms notifications getDoNotDisturb | tee /dev/stderr)" == "$1" ]]; }
    check "Game mode is off without a game" bash -c "$(declare -f vm desk dms quiet); $(declare -p ssh_opts port); quiet false && ! vm 'ls /run/user/1000/myos/playing'"
    # Steam starts each game with a program that has these words in its command.
    vm 'cat >~/game.sh' <<<'exec -a "reaper SteamLaunch AppId=322170 -- game" sleep 60'
    desk "niri msg action spawn -- flatpak run --filesystem=home --command=bash com.valvesoftware.Steam /var/home/tester/game.sh"
    check "Game mode starts with a game" wait_for 40 vm "ls /run/user/1000/myos/playing"
    sleep 10; photo games-4-playing
    save game-mode.txt vm 'journalctl --user -b --no-pager -u myos-game-mode; powerprofilesctl; dms ipc call inhibit status; dms ipc call notifications getDoNotDisturb; /usr/libexec/myos/may-download; ps -eo rss,args | grep -E "game-mode|powerprof|sleep"'
    check "No messages while playing" quiet true
    check "The screen stays on while playing" bash -c "$(declare -f vm desk dms); $(declare -p ssh_opts port); dms inhibit status | grep enabled"
    check "No downloads while playing" vm '! /usr/libexec/myos/may-download'
    check "Game mode ends with the game" wait_for 90 vm "! ls /run/user/1000/myos/playing"
    sleep 2
    check "Messages come again" quiet false
    check "Nothing of it keeps running" wait_for 90 vm '! pgrep -af "[m]yos/game-mode|[s]leep infinity"'

    drive="/run/media/tester/My Games" library="$drive/SteamLibrary" steam=.var/app/com.valvesoftware.Steam/.local/share/Steam
    part() { vm "lsblk -rno $2,LABEL | sed -n 's/ $1\$//p'"; }
    is_open() { vm "findmnt -n -o TARGET,FSTYPE,OPTIONS '$drive' | tee /dev/stderr | grep -w rw"; }
    desk "niri msg action spawn -- udisksctl mount -b $(part 'My.x20Games' PATH)"; sleep 5; photo games-5-password; keys t e s t e r ret
    check "A drive inside the PC can be opened with the password" wait_for 15 is_open
    vm "mkdir -p '$library/steamapps/compatdata/730' $steam/config; touch '$library/steamapps/appmanifest_'{730,228980}.acf"
    check "The Games window finds the games on it" vm "/usr/libexec/myos/games info | tee /dev/stderr | jq -e '.windows == [{device: \"$(part 'My.x20Games' PATH)\", name: \"My Games\", size: 7, open: true, games: 1, used: false}]'"
    desk "niri msg action spawn -- /usr/libexec/myos/welcome games"; sleep 6; keys down down down down down down down down; sleep 1; photo games-5b-drive; close_all
    vm "echo half >'$library/steamapps/compatdata/730/version'; cat >$steam/config/libraryfolders.vdf" <<VDF
"libraryfolders"
{
	"0"
	{
		"path"		"/var/home/tester/$steam"
	}
	"1"
	{
		"path"		"$library"
	}
}
VDF
    check "Games on a drive from Windows get a place for what that drive refuses" wait_for 30 vm "readlink '$library/steamapps/compatdata' | grep '$steam' && grep half '$library/steamapps/compatdata-old-1/730/version'"
    vm 'cat >/tmp/c.sh' <<'END'
cd "$1" || exit 1
! ln -s ../drive_c "${1%/*}/c:" || { echo "The drive takes such names after all."; exit 1; }
mkdir -p 730/pfx/dosdevices && ln -s ../drive_c "730/pfx/dosdevices/c:" && ls -la 730/pfx/dosdevices
END
    check "Steam can make the file there that every game for Windows needs" vm "flatpak run --filesystem=/tmp/c.sh:ro --command=bash com.valvesoftware.Steam /tmp/c.sh '$library/steamapps/compatdata'"
    # Steam and its games may talk to the service that opens drives. The Windows next to us is none of their business.
    other=$(part Windows PATH)
    check "Steam cannot open the drive with Windows by itself" vm "flatpak run --command=gdbus com.valvesoftware.Steam call --system --dest org.freedesktop.UDisks2 --object-path /org/freedesktop/UDisks2/block_devices/${other##*/} \
        --method org.freedesktop.UDisks2.Filesystem.Mount \"{'auth.no_user_interaction': <true>}\" 2>&1 | tee /dev/stderr | grep NotAuthorized"
    check "And neither does what opens drives with games" vm "systemctl start --no-ask-password myos-game-drive@$(part Windows UUID).service; ! findmnt /run/media/tester/Windows"
    save game-drives.txt root "cat /var/lib/myos/game-drives; journalctl -b --no-pager | grep -i 'game-drive'; lsblk -o PATH,LABEL,UUID,FSTYPE,MOUNTPOINTS"
    before=$(vm "cat /proc/sys/kernel/random/boot_id"); root "systemctl reboot" >/dev/null 2>&1
    check "The PC restarts" wait_for 240 vm "[ \"\$(cat /proc/sys/kernel/random/boot_id)\" != '$before' ] && systemctl --user is-active dms.service"
    check "The drive with games opens by itself, without the password" wait_for 30 is_open
    check "The other one stays closed" vm "! findmnt /run/media/tester/Windows"
    # Windows with "Fast startup" only sleeps, and then nobody may write on its drives.
    object=/org/freedesktop/UDisks2/block_devices/$(vm "basename '$(part 'My.x20Games' PATH)'")
    root "busctl call org.freedesktop.UDisks2 $object org.freedesktop.UDisks2.Filesystem Unmount 'a{sv}' 0; busctl call org.freedesktop.UDisks2 $object org.freedesktop.UDisks2.Filesystem Mount 'a{sv}' 2 as-user s tester options s ro" >>"$out/log.txt" 2>&1
    vm "systemctl --user restart myos-game-drives.service"
    check "It says so when Windows sleeps on that drive" wait_for 15 vm "find ~/.cache -name notification_history.json -exec cat {} + | grep -o 'Your drive with games is locked'"
    check "\"Fix a problem\" knows it too, and that this PC has no graphics card for games" vm "/usr/libexec/myos/repair game | tee /dev/stderr | jq -e '.found == [\"novulkan\", \"asleep\"]'"
    desk "niri msg action spawn -- /usr/libexec/myos/welcome repair"; sleep 5; keys down down down down down ret; sleep 8; photo games-6-reason
}

test_look() { # "Windows and animations", with only the keyboard, and every way a window can open
    start_modern_vm
    login_ready; no_background_downloads
    check "Desktop starts for the test of the look" log_in
    sleep 12
    now() { desk "/usr/libexec/myos/look info" | tee /dev/stderr; }
    is() { now | jq -e "$1"; }
    layout() { vm "cat ~/.config/niri/dms/layout.kdl" | tee /dev/stderr | grep -E "$1"; }
    before=$(now 2>/dev/null); echo "at first: $before" >>"$out/log.txt"
    check "It starts with the look that we chose" is '.gaps == 4 and .open == "grow" and .glow and .glass == 0 and .speed == 100 and .move == "smooth"'
    desk "niri msg action spawn -- gtk-launch org.myos.look"
    check "The window for it opens" wait_for 20 window_open "org.myos.welcome"
    sleep 4; photo look-1; keys down right right right ret # Grow, Fade, Rise, Unfold
    example() { desk "niri msg --json windows | jq -e 'any(.title == \"Example window\")'"; }
    check "An example window shows the way it opens" wait_for 8 example
    check "The keyboard stays on the page meanwhile" desk "niri msg --json focused-window | tee /dev/stderr | jq -e '.title == \"Windows and animations\"'"
    photo look-2-example; sleep 3
    check "It goes away by itself" wait_for 8 bash -c "$(declare -f vm desk example); $(declare -p ssh_opts port); ! example"
    check "Another way to open is kept" vm "grep unfold ~/.config/niri/myos-look.kdl"
    keys down down right right right right; sleep 2 # Stardust, Calm, Smooth, Bouncy, Speed, and one step faster
    check "Faster" is '.speed == 125'
    keys down end; sleep 2
    check "Rounder corners, on the real desktop too" layout "corner-radius 24"
    keys down home; sleep 2; keys down end; sleep 2; photo look-3-changed
    check "No frame and much space" is '.frame == 0 and .gaps == 32'
    keys ctrl-z; sleep 2
    check "The last change can be taken back" is '.frame == 0 and .gaps == 4'
    keys down right right right right; sleep 2; keys down spc; sleep 4; photo look-4-glass
    check "See-through menus, and no glow" is '.glass > 0 and (.glow | not)'
    desk "dms ipc call spotlight toggle"; sleep 3; photo look-5-menu; keys esc; sleep 1
    keys tab ret; sleep 4; photo look-6-like-new
    echo "after Like new: $(now 2>/dev/null)" >>"$out/log.txt"
    check "Like new is like new" [ "$(now 2>/dev/null)" = "$before" ]
    desk "niri msg action close-window"
    # Slow enough to see something in the pictures.
    desk "/usr/libexec/myos/look set speed 25"
    local way id
    for way in fade rise unfold stardust; do
        desk "/usr/libexec/myos/look set open $way"; sleep 1
        desk "niri msg action spawn -- foot"; sleep 1.3; photo "look-7-$way-opens"; sleep 2
        id=$(desk "niri msg --json focused-window" | jq -r .id); desk "niri msg action close-window --id $id"; sleep 0.4; photo "look-7-$way-closes"; sleep 2
    done
    save look.txt vm "cat ~/.config/niri/config.kdl ~/.config/niri/myos-look.kdl ~/.config/niri/dms/*.kdl; journalctl --user -b --no-pager -u niri | tail -40"
    check "The desktop understands every way" vm '! journalctl --user -b --no-pager -u niri | grep -i -E "shader|error (loading|parsing)|failed to (load|parse)" && niri validate -c ~/.config/niri/config.kdl'
    # Someone from before this page existed.
    vm "sed -i /myos-look/d ~/.config/niri/config.kdl"; desk "/usr/libexec/myos/look set glow off; /usr/libexec/myos/look set glow off"
    check "It also works with older settings" vm 'grep -c "^include.*myos-look" ~/.config/niri/config.kdl | grep -x 1 && niri validate -c ~/.config/niri/config.kdl'
    desk "/usr/libexec/myos/look reset"

    # A mistake in one of the files. Without help, niri would use none of them after the next login.
    vm "echo 'layout { gaps 33; }' >~/.config/niri/user.kdl; echo 'binds { Mod+T {' >~/.config/niri/dms/binds.kdl; ! niri validate"
    # Log out, as people do. With the old one still running, a second desktop ends at once.
    desk "niri msg action quit --skip-confirmation" >>"$out/log.txt" 2>&1; wait_for 30 vm "! systemctl --user is-active niri.service"; sleep 3
    root "rm -f /run/greetd.run; systemctl restart greetd"
    check "The desktop starts with a mistake in the window settings" wait_for 90 vm "ls ~/.config/niri/dms/binds.kdl.mistake && systemctl --user is-active dms.service && niri validate"
    check "Only that file is set aside" vm "grep 'gaps 33' ~/.config/niri/user.kdl && [ \$(find ~/.config/niri -name '*.mistake' | wc -l) = 1 ]"
    check "A message says so" wait_for 30 vm "grep -rhoE --include=notification_history.json 'not used any more: binds.kdl.mistake' ~/.cache"
    sleep 2; photo look-8-mistake
}

test_everyday() { # what people do without thinking about it, on a PC in Portuguese
    local kind fs loop sticks=()
    # USB sticks as they are sold (exFAT), from a Windows PC (NTFS), small old ones (FAT), and one that somebody
    # just pulled out of a Windows PC. Windows leaves a mark on it then, and Linux likes to refuse those.
    # "asleep" is the drive of a Windows that did not really shut down. Writing to that one can damage it.
    { printf HIBR; head -c 8188 /dev/zero; } >"$out/hiberfil.sys"
    for kind in exfat ntfs vfat pulled asleep; do
        truncate -s 200M "$out/$kind.img"; echo 'start=2048, type=7' | sfdisk -q "$out/$kind.img"
        loop=$(sudo losetup -fP --show "$(realpath "$out/$kind.img")")
        case "$kind" in ntfs | pulled | asleep) sudo mkfs.ntfs -Q -q -L from-windows "${loop}p1" ;; *) sudo "mkfs.$kind" "${loop}p1" ;; esac >>"$out/log.txt" 2>&1
        [[ $kind != asleep ]] || sudo ntfscp -q "${loop}p1" "$out/hiberfil.sys" hiberfil.sys
        sudo losetup -d "$loop"
        [[ $kind != pulled ]] || python3 "$(dirname "$0")/pulled-out.py" "$out/$kind.img" $((2048 * 512))
        sticks+=(-drive "if=none,id=$kind,file=$out/$kind.img,format=raw")
    done
    start_modern_vm -device qemu-xhci,id=usb3 "${sticks[@]}" -object filter-dump,id=traffic,netdev=net,file="$out/traffic.pcap"
    login_ready; no_background_downloads
    no_weather() { # from all traffic since power-on. Our own question has to be in the list, or the list proves nothing.
        sleep 10; vm "getent ahosts example.com" >/dev/null
        python3 -I tests/asked-names.py "$out/traffic.pcap" | tee "$out/asked-names.txt"
        grep -qx example.com "$out/asked-names.txt" && ! grep -E 'open-meteo|ip-api|weather' "$out/asked-names.txt"
    }
    check "The login screen asks nobody for the weather" no_weather
    photo everyday-0-login
    # What the installer writes down.
    root "localectl set-locale LANG=pt_PT.UTF-8; localectl set-x11-keymap pt"
    check "Desktop starts for the everyday test" log_in
    sleep 15
    check "The chosen language is in use" desk 'v=$(systemctl --user show-environment | grep ^LANG=); echo "$v"; [ "$v" = LANG=pt_PT.UTF-8 ] && [ "$(LANG=pt_PT.UTF-8 locale charmap)" = UTF-8 ]'
    check "Names with accents work in the terminal" desk 'export LANG=pt_PT.UTF-8; mkdir -p ~/Documents; echo "olá" > ~/Documents/ação.txt; ls ~/Documents | grep -x "ação.txt" && ls --help | grep -i -E "^(uso|utilização):"'
    desk "niri msg action spawn -- thunar; niri msg action spawn -- foot -e sh -c 'ls --color ~/Documents; echo ação ç ã é; sleep 60'"; sleep 6; photo everyday-1-language
    close_all
    check "Our own windows speak the language" wait_for 30 desk "niri msg --json windows | jq -e 'any(.title == \"Bem-vindo\")' || { setsid -f /usr/libexec/myos/welcome </dev/null >/dev/null 2>&1; sleep 4; false; }"
    sleep 2; photo everyday-1b-welcome; close_all
    check "So do the app menu, the messages and the list of shortcuts" desk '. /usr/lib/os-release; for n in Ficheiros Jogos "Começar de novo"; do grep -rqx "Name\[pt\]=$n" /usr/share/applications || exit 1; done; export LANG=pt_PT.UTF-8
        [ "$(/usr/libexec/myos/words "%1 was updated" "$NAME")" = "$NAME foi atualizado" ] && grep -F shortcuts-pt ~/.config/niri/myos-words.kdl && niri validate'
    keys meta_l-f1
    check "The Windows key and F1 show all shortcuts" wait_for 15 desk "niri msg --json windows | jq -e 'any(.title == \"Atalhos\")'"
    sleep 3; photo everyday-1c-shortcuts; keys meta_l-f1; sleep 2
    check "The same keys close them" desk "niri msg --json windows | jq -e 'all(.title != \"Atalhos\")'"
    desk "dms ipc call spotlight toggle"; sleep 2; keys j o g o s; sleep 2; photo everyday-1d-menu; keys esc; sleep 1; close_all
    keys meta_l; sleep 2; keys 1 2 x 3 comma 5; sleep 3; photo everyday-1d-sum; keys ret; sleep 2
    check "The app menu does sums" desk "timeout 5 wl-paste -n | tee /dev/stderr | grep -x 42"

    for kind in exfat ntfs vfat pulled asleep; do
        case "$kind" in pulled | asleep) fs=ntfs ;; *) fs=$kind ;; esac
        monitor "device_add usb-storage,id=stick-$kind,drive=$kind,bus=usb3.0,removable=on"
        # The way the file manager does it: no password, and it lands where every app finds it.
        stick="d=\$(lsblk -rno PATH,FSTYPE,RM | awk '\$2 == \"$fs\" && \$3 == 1 {print \$1}'); echo \"drive: \$d\"; [ -b \"\$d\" ]"
        folder="f=\$(findmnt -rno TARGET \"\$d\"); echo \"folder: \$f\"; [ -d \"\$f\" ]"
        if [[ $kind == ntfs ]]; then
            check "A message says that a USB stick is there" wait_for 30 vm "systemctl --user list-units --no-legend 'myos-stick@*' | grep running"
            sleep 4; photo everyday-1e-stick; click 1114 115
            check "Pressing it opens the stick" wait_for 20 desk "niri msg --json windows | jq -e 'any(.title // \"\" | test(\"from-windows\"))'"
            photo everyday-1f-stick-open; close_all
            # Opening, closing and changing a drive makes the system announce it again.
            root "udevadm trigger --settle -c change --subsystem-match=block" >>"$out/log.txt" 2>&1; sleep 3
            check "The message comes only once" vm "journalctl --user -b --no-pager -o cat -u 'myos-stick@*' | grep -c Started; ! systemctl --user list-units --no-legend 'myos-stick@*' | grep running && ! pgrep -af '[n]otify-send.*from-windows'"
        fi
        check "A USB stick ($kind) opens" wait_for 40 vm "$stick && { gio mount -d \"\$d\"; $folder; }"
        if [[ $kind == asleep ]]; then
            check "Nothing gets written to a Windows that only sleeps" vm "$stick && $folder && ls \"\$f/hiberfil.sys\" && ! touch \"\$f/new\" && gio mount -e \"\$f\""
        else check "Files can be put on it, and it can be taken out ($kind)" vm "$stick && $folder && cp ~/Documents/ação.txt \"\$f/\" && gio mount -e \"\$f\" && ! findmnt \"\$d\""; fi
        save "stick-$kind.txt" root "lsblk -o PATH,FSTYPE,RM,SIZE,MOUNTPOINTS; findmnt -t fuseblk,exfat,vfat,ntfs3,ntfs; journalctl -b -k --no-pager | grep -v audit | tail -15; journalctl -b -u udisks2 --no-pager | tail"
        monitor "device_del stick-$kind"; sleep 2
        [[ $kind != ntfs ]] || check "Without the stick the message is gone" vm "! systemctl --user list-units --no-legend 'myos-stick@*' | grep running"
    done

    # A phone. The first one only charges, so it shows nothing. Then someone allows it on its screen.
    mkdir -p "$out/phone"
    monitor "device_add usb-mtp,id=phone,rootdir=$(realpath "$out/phone"),desc=Telefone,bus=usb3.0"
    check "A message says that a phone is there" wait_for 30 vm "systemctl --user list-units --no-legend 'myos-phone@*' | grep running"
    sleep 4; photo everyday-1h-phone; click 1114 115; sleep 14; photo everyday-1i-phone-closed
    check "Its button says when the phone is still closed" vm "pgrep -af '[n]otify-send.*(Tentar|Try)'"
    mkdir -p "$out/phone/DCIM"; convert -size 200x200 plasma: "$out/phone/DCIM/holiday.jpg"
    monitor "device_del phone"; sleep 3; monitor "device_add usb-mtp,id=phone2,rootdir=$(realpath "$out/phone"),desc=Telefone,bus=usb3.0"
    wait_for 30 vm "systemctl --user list-units --no-legend 'myos-phone@*' | grep running"; sleep 4; click 1114 115
    check "Its button shows what is on the phone" wait_for 30 desk "gio mount -li | grep activation_root; niri msg --json windows | tee /dev/stderr | jq -e 'any(.app_id | test(\"unar\"))'"
    check "Photos can be copied from it" wait_for 20 desk 'r=$(gio mount -li | sed -n "s/.*activation_root=\(mtp.*\)/\1/p" | head -1); d=$(gio list "$r" | head -1); gio copy "${r%/}/$d/DCIM/holiday.jpg" ~/holiday.jpg; stat -c %s ~/holiday.jpg'
    photo everyday-1j-phone-open; save phone.txt desk "gio mount -li; journalctl --user -b --no-pager -u 'myos-phone@*'; udevadm info /dev/bus/usb/*/* | grep -E 'DEVNAME|MTP|GPHOTO|MODEL='"
    monitor "device_del phone2"; close_all

    keys print; sleep 3; keys ret
    # Emoji with the Windows key and ".", as on Windows. Searched for in Portuguese and without the accents.
    desk "niri msg action spawn-sh -- 'foot --app-id typing sh -c \"cat >/tmp/typed.txt\"'"; sleep 4
    keys meta_l-dot
    check "The Windows key and the dot open the emoji" wait_for 15 desk "niri msg --json focused-window | jq -e '.title == \"Emojis\"'"
    sleep 4; photo everyday-1f-emoji; keys c o r a c a o; sleep 1; photo everyday-1g-emoji; keys ret; sleep 3; keys ret ctrl-d
    check "The emoji is written where someone was typing" wait_for 10 vm "cat /tmp/typed.txt; grep -x 😍 /tmp/typed.txt"
    check "It is remembered, and copied too" desk "cat ~/.local/state/myos/emoji.json; grep 😍 ~/.local/state/myos/emoji.json && [ \"\$(timeout 5 wl-paste -n)\" = 😍 ]"
    check "The disk in the menu with Wi-Fi is the whole drive, not the locked 14 MB" desk 'place=$(dms ipc call processlist drive); echo "$place"; [ "$place" != / ] && [ "$(df -BG --output=size "$place" | tail -n 1 | tr -dc 0-9)" -gt 5 ]'
    check "A picture of the screen is saved with the Print key, in the right folder" wait_for 10 vm "cat ~/.config/niri/myos-folders.kdl; ls -d ~/*; ls ~/Imagens/Screenshots/*.png"
    # The message has a small picture of it, and a button that opens the drawing tool.
    desk "dms ipc call notifications clearAll" >/dev/null; sleep 2; keys print; sleep 3; keys ret
    check "A message in the language of the desktop says so" wait_for 10 vm "pgrep -af '[n]otify-send.*Captura de ecrã guardada'"
    sleep 2; photo everyday-1k-screenshot; click 1050 173
    drawing() { desk "niri msg --json layers | jq -e 'any(.namespace == \"dms:screenshot-markup\")'"; }
    check "Its button opens the drawing tool" wait_for 10 drawing
    sleep 2; click 500 300 560 330 620 380 700 420; sleep 1; photo everyday-1l-drawing; keys ret
    check "The drawn one is saved next to it, and it differs" wait_for 15 desk 'cd ~/Imagens/Screenshots; ls -la; one=$(ls *"(2).png") && python3 -c "import sys; from PIL import Image, ImageChops; a, b = (Image.open(x).convert(\"RGB\") for x in sys.argv[1:]); print(a.size, b.size, ImageChops.difference(a, b).getbbox()); sys.exit(a.size != b.size or not ImageChops.difference(a, b).getbbox())" "${one% (2).png}.png" "$one"'
    check "Nothing of it stays in memory" vm '! ls "/run/user/$(id -u)" | grep -E "ppm"'

    # A picture from the web as wallpaper. Two kinds: the desktop knows .webp itself, .avif has to be made into another one.
    behind() { photo everyday-1l-wallpaper && convert "$out/everyday-1l-wallpaper.png" -alpha off -crop 1280x500+0+100 -fuzz 12% -fill black +opaque "$1" -fill white -opaque "$1" -format '%[fx:int(mean*100)]' info: | tee -a "$out/log.txt" | awk '{exit !($1 >= 90)}'; }
    ffmpeg -y -loglevel error -f lavfi -i color=magenta:s=1600x900 -frames:v 1 "$out/férias.webp"
    ffmpeg -y -loglevel error -f lavfi -i color=lime:s=1600x900 -frames:v 1 -c:v libaom-av1 -still-picture 1 "$out/praia.avif"
    tar -c -C "$out" férias.webp praia.avif | vm "tar -x -C ~/Imagens"; close_all
    check "The file manager has one wallpaper entry, and it is ours" vm "grep -c 'myos/wallpaper %f' /etc/xdg/Thunar/uca.xml | grep -x 1 && ! ls /usr/lib64/thunarx-3 | grep wallpaper"
    desk "dms ipc call notifications clearAll" >/dev/null; desk "niri msg action spawn-sh -- '/usr/libexec/myos/wallpaper ~/Imagens/férias.webp'"
    check "A .webp picture becomes the wallpaper" wait_for 20 behind magenta
    desk "niri msg action spawn-sh -- '/usr/libexec/myos/wallpaper ~/Imagens/praia.avif'"
    check "So does an .avif picture" wait_for 30 behind lime
    vm "rm ~/Imagens/férias.webp ~/Imagens/praia.avif"; sleep 4
    check "It stays when the picture is deleted" desk "ls -la ~/.local/share/backgrounds; f=\$(dms ipc call wallpaper get); echo \"\$f\"; [ -s \"\$f\" ] && ! pgrep -af '[m]yos/wallpaper'"
    # The corners. People throw the mouse into them.
    check "Nothing is open yet" desk "niri msg --json layers | jq -c '[.[].namespace]'; niri msg --json layers | jq -e 'any(.namespace | test(\"popout|context-menu\")) | not'"
    click 0 0; sleep 2; photo everyday-1l-corner-menu
    check "The top left corner opens the menu" desk "niri msg --json layers | jq -e 'any(.namespace == \"dms:popout\")' && niri msg --json overview-state | jq -e '.is_open | not'"
    keys esc; sleep 1; click 0 800; sleep 2; photo everyday-1l-corner-windows # 799 ends up a hundredth of a pixel above the corner
    check "The bottom left corner shows all windows" desk "niri msg --json overview-state | jq -e .is_open"
    keys esc; sleep 1
    # A right click on the desktop shows the ones from before, to go back.
    button=right click 640 300; sleep 3; photo everyday-1l-right-click
    check "A right click on the desktop opens a menu" desk "niri msg --json layers | jq -e 'any(.namespace == \"dms:context-menu\")'"
    keys esc; sleep 1
    vm "cp /usr/share/backgrounds/myos/dark-night.jpg ~/.config/background"
    check "An app can set it too" wait_for 20 desk "f=\$(dms ipc call wallpaper get); echo \$f; cmp \"\$f\" /usr/share/backgrounds/myos/dark-night.jpg"

    # A VPN file, as work or a VPN company sends it. The other end of it runs in the same virtual PC.
    vpn_files "$out/vpn" 10.0.2.15 >>"$out/log.txt" 2>&1
    tar -c -C "$out/vpn" . | vm "mkdir -p ~/vpn; tar -x -C ~/vpn; echo nonsense > ~/vpn/broken.ovpn"
    root "cp /var/home/tester/vpn/*.{crt,key,conf} /etc/openvpn/server/; systemctl start openvpn-server@server; sleep 2; systemctl is-active openvpn-server@server" >>"$out/log.txt" 2>&1
    # Keys that only some keyboards have.
    close_all; keys computer
    check "The key for files opens them" wait_for 20 window_open thunar
    close_all; desk "dms ipc call notifications clearAll" >/dev/null; keys mail
    check "The key for mail says that there is no mail app yet" wait_for 20 vm "pgrep -af 'notify-send.*Thunderbird'"
    sleep 3; photo everyday-1m-mail-key
    desk "dms ipc call notifications clearAll" >/dev/null; sleep 1; desk "niri msg action spawn-sh -- 'gio open mailto:someone@example.org'"
    check "So does a click on a mail address" wait_for 20 vm "pgrep -af 'notify-send.*Thunderbird'"
    desk "dms ipc call notifications clearAll; /usr/libexec/myos/shortcut touchpad" >/dev/null 2>&1
    check "The key for the touchpad switches it off" desk "niri validate && grep off ~/.config/niri/myos-touchpad.kdl"
    desk "/usr/libexec/myos/shortcut touchpad" >/dev/null 2>&1
    check "And on again" desk "niri validate && [ ! -e ~/.config/niri/myos-touchpad.kdl ]"
    desk "dms ipc call notifications clearAll" >/dev/null
    vpn_on() { vm "nmcli -g NAME connection show --active | grep -x Trabalho && ip -4 addr | grep 10.99.0."; }
    desk "dms ipc call notifications clearAll" >/dev/null; desk "niri msg action spawn-sh -- 'gio open ~/vpn/Trabalho.ovpn'"
    check "A VPN file opens with a double-click" wait_for 20 vm "nmcli -g NAME,TYPE,AUTOCONNECT connection | grep -x Trabalho:vpn:no"
    sleep 4; photo everyday-1m-vpn
    check "Nothing connects before someone says so" bash -c "$(declare -f vm vpn_on); $(declare -p ssh_opts port); ! vpn_on"
    click 1114 115
    check "Its button connects it" wait_for 40 vpn_on
    sleep 3; photo everyday-1n-vpn-on; keys meta_l; sleep 3; keys t r a b a l h o; sleep 3; photo everyday-1o-vpn-menu; keys ret
    check "Its name in the app menu switches it off" wait_for 20 vm "! nmcli -g NAME connection show --active | grep -x Trabalho"
    keys esc; sleep 1; desk "niri msg action spawn-sh -- 'gio open ~/vpn/broken.ovpn'"
    check "A broken VPN file says so" wait_for 20 vm "grep -rhoE --include=notification_history.json 'VPN não funciona' ~/.cache"
    save vpn.txt root "journalctl -b --no-pager -o cat -u NetworkManager -u openvpn-server@server | grep -i vpn | tail -60; ls -laZ /var/home/tester/.local/share/networkmanagement/certificates; journalctl -b --no-pager | grep -i 'avc.*denied' | tail"
    root "systemctl stop openvpn-server@server" >>"$out/log.txt" 2>&1; close_all
    # Sharing the internet, as the hotspot does it. There is no Wi-Fi in here, so the other device hangs on a pretend cable.
    vm "cat >/tmp/share.sh" <<'END'
ip link add share0 type veth peer name guest0; ip netns add guest; ip link set guest0 netns guest; mkdir -p /etc/netns/guest; echo nameserver 10.42.0.1 >/etc/netns/guest/resolv.conf
nmcli device set share0 managed yes; nmcli connection show share >/dev/null 2>&1 || nmcli connection add type ethernet ifname share0 con-name share ipv4.method shared ipv6.method ignore
nmcli connection up share || exit 1
ip -n guest link set guest0 up; ip -n guest address add 10.42.0.50/24 dev guest0; ip -n guest route add default via 10.42.0.1
pgrep -a dnsmasq; ip netns exec guest curl -sSL -m 20 -o /dev/null -w '%{http_code}\n' https://flathub.org/ | tee /dev/stderr | grep -x 200
END
    check "Another device gets the internet from this PC" wait_for 60 root "bash /tmp/share.sh"
    root "nmcli connection delete share; ip netns delete guest; rm -r /etc/netns/guest; journalctl -b --no-pager -u NetworkManager | grep -i -E 'dnsmasq|share' | tail -15" >>"$out/log.txt" 2>&1
    loud="wpctl get-volume @DEFAULT_AUDIO_SINK@"
    desk "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.5"
    wait_for 15 desk "dms ipc call audio status | tee /dev/stderr | grep 'Output: 50%'" >>"$out/log.txt" 2>&1 # the desktop has to notice that first, it counts from what it knows
    keys volumeup; sleep 1; photo everyday-2-louder
    check "The volume keys work" desk "$loud; $loud | grep -x 'Volume: 0.55'"
    keys audiomute; sleep 1
    check "The mute key works" desk "$loud | grep MUTED"; keys audiomute
    # The app is a terminal here. What it copied belongs to it, and goes away together with its window.
    copy() { desk "niri msg action spawn -- foot --app-id copier sh -c 'sleep 2; wl-copy --foreground \"\$1\"; sleep 60' - '$1'"; sleep 6; }
    copy "copied text"; close_all; sleep 2
    check "Copied text is still there after closing the app" desk "wl-paste | grep -x 'copied text'"
    copy "a password"; vm "pkill -x wl-copy"; sleep 2; close_all
    check "What an app takes back itself does not return" desk "! wl-paste | grep 'a password'"
    vm "echo gone > ~/Documents/old.txt; gio trash ~/Documents/old.txt" >>"$out/log.txt" 2>&1
    check "A deleted file can be brought back" vm 'gio trash --list | grep old.txt && gio trash --restore "$(gio trash --list | awk "/old.txt/{print \$1}")" && grep gone ~/Documents/old.txt'

    locked="dms ipc call lock isLocked | grep -x"
    keys meta_l-l
    check "The screen locks" wait_for 15 desk "$locked true"
    sleep 3; photo everyday-3-locked
    # The worst moment for a crash: nobody may get in without the password, and the owner must still get in with it.
    root "pkill -9 -f 'dms qs -p /run/myos/desktop'"; sleep 8; photo everyday-3-locked-crash
    check "It stays locked when the lock screen crashes" wait_for 30 desk "$locked true"
    sleep 2
    keys w r o n g ret; sleep 5; photo everyday-4-wrong
    check "A wrong password does not open it" desk "$locked true"
    keys t e s t e r ret
    check "The right password opens it" wait_for 15 desk "$locked false"
    sleep 2; photo everyday-5-unlocked
    # Everything of sleeping but the hardware: programs are told, frozen for five seconds, and wake up again. The
    # pretend graphics card of a virtual PC does not survive more. Real sleep still needs a real PC.
    root "cat /sys/power/pm_test; echo freezer >/sys/power/pm_test && systemctl suspend" >>"$out/log.txt" 2>&1; sleep 14
    check "After sleeping, the screen asks for the password" root "journalctl -b -k --no-pager | grep 'PM: suspend exit' && sudo -u tester XDG_RUNTIME_DIR=/run/user/1000 dms ipc call lock isLocked | grep -x true"
    photo everyday-5-slept
    keys t e s t e r ret
    check "And opens with it" wait_for 15 desk "$locked false"

    # Two windows, one press on Alt+Tab.
    close_all; desk "niri msg action spawn -- foot"; sleep 3; desk "niri msg action spawn -- thunar"; sleep 5
    in_front() { desk "niri msg --json focused-window | jq -r .app_id"; }
    before=$(in_front); keys alt-tab; sleep 2; after=$(in_front)
    check "Alt and Tab go to the other window" bash -c "echo 'first $before, then $after'; [[ '$before' == *hunar* && '$after' == foot ]]"

    # Someone's programs must not end together with the part of the desktop that started them.
    close_all; keys meta_l; sleep 3; keys f i c h e i r o s; sleep 3; keys ret; sleep 6
    check "A program from the app menu has a place of its own" vm "grep app-dms /proc/\$(pgrep -x -i thunar | head -1)/cgroup"
    before=$(vm "pgrep -x -i thunar | head -1"); desk "systemctl --user restart dms.service"; sleep 3
    check "It stays open when the desktop part starts again" desk "[ \"\$(pgrep -x -i thunar | head -1)\" = '$before' ] && niri msg --json windows | jq -e 'any(.app_id | test(\"unar\"))'"

    # Programs crash. That must never leave someone in front of a black screen.
    root "pkill -9 -f 'dms qs -p /run/myos/desktop'"; sleep 2
    check "The bar comes back when it crashes" wait_for 40 desk "systemctl --user is-active dms.service && niri msg --json layers | jq -e 'any(.namespace | test(\"bar\"))'"
    desk "niri msg action quit -s" # what "Log out" in the menu does
    check "Logging out leads to the login screen" login_ready
    sleep 6; photo everyday-7-logged-out
    ours() { root "pgrep -af '[-]p /run/myos/desktop/login-screen'"; }
    check "The login screen speaks the Portuguese of Portugal" eval 'ours && vm "grep -h \"Palavra-passe\\.\\.\\.\" /run/myos/desktop/login-screen/translations/poexports/pt_PT.json"'
    root "umount -l /run/myos/desktop; systemctl restart greetd"; sleep 5
    check "Without our copy of its files, the login screen comes with its own" eval 'login_ready && ! ours && root "pgrep -af dms-greeter-shell"'
    # With a short wait, instead of ten minutes.
    root "systemctl start run-myos-desktop.mount; sed -i 's|^command = \"/usr/libexec/myos/login-screen|command = \"/usr/bin/env MYOS_LOGIN_OFF=20 /usr/libexec/myos/login-screen|' /etc/greetd/config.toml; systemctl restart greetd"; sleep 5; login_ready; sleep 6; photo everyday-7-login-screen
    check "The screen goes off when nobody logs in" wait_for 60 is_off
    keys esc; sleep 3
    check "A key wakes it up" bash -c "$(declare -f photo is_off); $(declare -p out screen); ! is_off"
    keys t e s t e r ret
    check "Logging in again works" wait_for 60 vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service"
    sleep 10; photo everyday-8-again
    check "Saved passwords of apps are open after logging in" vm "busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/login org.freedesktop.Secret.Collection Locked | grep -x 'b false'"
    # Only now: this needs a login with the password, as people do it, and not the shortcut the tests take.
    desk "niri msg action spawn -- foot sh -c 'pkexec touch /root/allowed; echo ended with \$?; sleep 60'"; sleep 6; photo everyday-6-password
    # A wrong one first. Its makers had no text in our languages for that: build/missing-words.json
    keys w r o n g ret; sleep 5; photo everyday-6-wrong
    check "A wrong password is answered in Portuguese" vm 'grep -h "Palavra-passe incorreta - tente novamente" /run/myos/desktop/translations/poexports/pt_PT.json | wc -l | grep -x 1'
    keys ctrl-a t e s t e r ret
    check "A program that needs the password asks for it" wait_for 15 root "test -e /root/allowed"
    save password.txt root 'loginctl list-sessions; loginctl show-user tester -p Display; loginctl show-session "$(loginctl show-user tester -P Display)" -p Id -p Type -p Class -p State; journalctl -b --no-pager | grep -i -E "polkit|pkexec" | tail -30'
    # "Password, time zone and keyboard", with only the keyboard. "toquio" must find "Tóquio".
    close_all; before=$(vm "readlink /etc/localtime")
    desk "niri msg action spawn -- /usr/libexec/myos/welcome account"; sleep 6; photo everyday-8a-account
    keys down down ret; sleep 2; keys t o q u i o; sleep 2; photo everyday-8b-time-zone; keys ret
    check "Another time zone, without a password" wait_for 15 vm "readlink /etc/localtime | grep Asia/Tokyo"
    sleep 4; photo everyday-8c-time-in-tokyo
    root "ln -sfn $before /etc/localtime; systemctl try-restart systemd-timedated"
    # Another keyboard: the German one has Y and Z in each other's place.
    keys down down down ret; sleep 2; keys a l e m; sleep 2; photo everyday-8c-keyboards; keys ret
    layout_is() { desk "niri msg --json keyboard-layouts | tee /dev/stderr | jq -e '.names[.current_idx] | test(\"$1\")'"; }
    check "Another keyboard works right away, without a password" wait_for 15 layout_is "^German$"
    sleep 1; keys y z; sleep 1; photo everyday-8c-try-the-keyboard; keys esc; sleep 1
    check "It is there for the login screen too" vm "localectl status; busctl get-property org.freedesktop.locale1 /org/freedesktop/locale1 org.freedesktop.locale1 X11Layout | grep -x 's \"de\"'"
    # One without Latin letters: English must stay, or no password can be typed any more.
    keys g r e g o; sleep 2; keys ret
    check "With a Greek keyboard, the American one stays as well" wait_for 15 vm "busctl get-property org.freedesktop.locale1 /org/freedesktop/locale1 org.freedesktop.locale1 X11Layout | grep -x 's \"us,gr\"'"
    check "And the Greek one is on" wait_for 15 layout_is "^Greek$"
    sleep 1; keys a b c; sleep 1; photo everyday-8c-greek
    keys meta_l-shift-spc
    check "Windows key, Shift and Space change between the two" wait_for 5 layout_is "^English"
    keys a b c; sleep 1; photo everyday-8c-greek-and-english; keys esc; sleep 1
    keys i n g l spc u s; sleep 2; photo everyday-8c-keyboard-back; keys ret
    check "And back again" wait_for 15 layout_is "^English .US.$"
    keys ret; sleep 1
    keys down ret; sleep 1; keys w r o n g ret c a s a spc a z u l spc p e q u e n a ret c a s a spc a z u l spc p e q u e n a ret; sleep 6; photo everyday-8d-wrong-password
    check "With the wrong password it stays as it was" vm "echo tester | sudo -k -S -p '' true"
    keys t e s t e r ret; sleep 1; keys ret; sleep 1; keys ret; sleep 8; photo everyday-8e-password-changed
    new() { vm "echo 'casa azul pequena' | sudo -k -S -p '' $*"; }
    check "The password can be changed" wait_for 15 new true
    check "The old one opens nothing any more" vm "! echo tester | sudo -k -S -p '' true"
    desk "niri msg action quit -s"; login_ready; sleep 6
    keys c a s a spc a z u l spc p e q u e n a ret
    check "The new one opens the login screen" wait_for 60 vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service"
    check "And the saved passwords of apps" wait_for 20 vm "busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/login org.freedesktop.Secret.Collection Locked | grep -x 'b false'"
    new "bash -c 'echo tester:tester | chpasswd'" >>"$out/log.txt" 2>&1; sleep 5
    root "pkill -9 -u tester -x niri"
    check "When the whole desktop crashes, the login screen comes back" wait_for 60 login_ready
    sleep 5; photo everyday-9-crashed
    keys t e s t e r ret
    check "And logging in works again" wait_for 60 vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service"
    save session.txt root "loginctl list-sessions; journalctl -b --no-pager -u greetd | tail -40; journalctl -b --no-pager _UID=1000 -p warning | tail -80"
    save asked-names-all.txt python3 -I tests/asked-names.py "$out/traffic.pcap" # to read: whom did the PC contact by itself?
}

test_print() { # and other things around a PC: phones and shared folders. The build machine pretends to be them.
    start_modern_vm -device qemu-xhci,id=usb3
    login_ready; no_background_downloads
    check "Desktop starts for the printing test" log_in
    sleep 20
    check "Nothing for printing runs before someone prints" vm 'systemctl is-active cups.socket && ! systemctl is-active cups.service avahi-daemon.service ipp-usb.service'
    check "The printer page wakes the print service" desk 'dms ipc call settings openWith printers; sleep 3; systemctl is-active cups.socket; lpstat -h localhost:631 -r | grep "is running" && systemctl is-active cups.service'
    sleep 5; photo printers
    check "Asking for a name on the local network wakes what finds it" vm 'getent hosts nobody-here.local; systemctl is-active avahi-daemon.service'
    root "systemctl stop avahi-daemon.service"
    check "An app can look for printers on the network" vm 'busctl --system call org.freedesktop.Avahi / org.freedesktop.Avahi.Server GetVersionString && systemctl is-active avahi-daemon.service'
    check "A printer can be added without a driver" root 'lpadmin -p Test_printer -E -v ipp://10.0.2.2:8631/ipp/print -m everywhere && lpstat -p -d'
    vm "echo 'Hello printer.' > ~/letter.txt; lp -d Test_printer ~/letter.txt" >>"$out/log.txt" 2>&1
    check "A page really comes out" wait_for 90 bash -c 'find printed -type f -size +200c | grep .'
    # Real printers have a name instead of a fixed number.
    scp "${ssh_opts[@]}" -P "$port" tests/pretend-name.py tester@127.0.0.1: >>"$out/log.txt" 2>&1
    root "systemd-run --unit=pretend-name python3 /var/home/tester/pretend-name.py test-printer.local 10.0.2.2" >>"$out/log.txt" 2>&1
    check "A printer can be reached by its name" wait_for 30 vm "getent hosts test-printer.local | grep '^10.0.2.2 '"
    check "A printer can be added by its name" root 'lpadmin -p Named_printer -E -v ipp://test-printer.local:8631/ipp/print -m everywhere && lpstat -p Named_printer; lpadmin -x Named_printer'
    root "systemctl stop pretend-name"

    mkdir -p "$out/phone/Pictures"; echo "a day at the sea" >"$out/phone/Pictures/holiday.txt"
    monitor "device_add usb-mtp,id=phone,bus=usb3.0,rootdir=$(realpath "$out/phone"),desc=Phone"
    phone='p=$(gio mount -li | grep -o "mtp://[^ ]*" | head -n 1); p=${p%/}; [ -n "$p" ]'
    check "A phone shows up when it is plugged in" wait_for 60 vm "$phone"
    check "The pictures on it can be copied" vm "$phone && { gio mount \"\$p\"; gio copy \"\$p/Phone/Pictures/holiday.txt\" ~/from-phone.txt && grep 'a day at the sea' ~/from-phone.txt; }"
    check "A shared folder of a Windows PC can be opened" vm "gio mount -a smb://10.0.2.2:4455/photos; gio cat smb://10.0.2.2:4455/photos/hello.txt | grep 'Hello from another PC'"
    desk "niri msg action spawn -- thunar"; sleep 8; photo phone
    # Settings floated above everything, so what opened next was hidden behind it.
    check "A window that opens is not hidden behind Settings" desk 'niri msg --json windows | jq -c ".[] | [.app_id, .title, .is_floating]" && niri msg --json windows | jq -e "length > 1 and all(.is_floating | not)"'
    save phone.txt vm "gio mount -li; journalctl --user -b --no-pager | grep -i -E 'mtp|gvfs' | tail -20"
    desk "niri msg action close-window"; monitor "device_del phone"

    desk "niri msg action spawn -- simple-scan"
    check "The scan app opens" wait_for 30 window_open "simple.?scan"
    sleep 3; photo scan
    # The driver for HP scanners asks the print service for printers and never hangs up. So the service stays on as
    # long as the scan app is open. A person closes the app when done.
    save scan-connections.txt root "ss -xp; ss -tnp | grep 631"
    desk "niri msg action close-window"
    check "The scan app closes" wait_for 15 vm "! pgrep -x simple-scan"
    root "systemctl stop avahi-daemon.service"; desk "dms ipc call settings close"
    # It is needed until the printer says it is done, which takes longer than the paper coming out.
    check "What was printed is not kept on the PC" wait_for 60 root "lpstat -W completed -o | grep Test_printer; ! ls /var/spool/cups | grep '^d'"
    check "The print service stops again by itself" wait_for 240 vm "! systemctl is-active cups.service"
    save print.txt root "ss -xp | grep cups; ss -tnp | grep 631; lpstat -t; systemctl status cups.service cups.socket --no-pager; journalctl -b -u cups -u avahi-daemon --no-pager | tail -60; ls -la /etc/cups; ls /etc/cups/ppd"
}

test_erase() { # "Erase a USB drive": it does what it says, and never to a drive inside the PC
    local dev
    truncate -s 300M "$out/full.img" "$out/empty.img" "$out/inside.img"
    echo 'start=2048, type=c' | sfdisk -q "$out/full.img"
    echo secret-of-the-sea >"$out/beach.txt"
    { mkfs.vfat --offset 2048 -n HOLIDAY "$out/full.img"; mcopy -i "$out/full.img@@1M" "$out/beach.txt" ::beach.txt; mkfs.ext4 -q -L INSIDE "$out/inside.img"; } >>"$out/log.txt" 2>&1
    start_modern_vm -device qemu-xhci,id=usb3 -drive "if=none,id=full,file=$out/full.img,format=raw" -drive "if=none,id=empty,file=$out/empty.img,format=raw" \
        -drive "if=virtio,file=$out/inside.img,format=raw"
    no_background_downloads
    check "Desktop starts for the erase test" log_in
    sleep 10; close_all
    monitor "device_add usb-storage,id=full,drive=full,bus=usb3.0,removable=on"; sleep 5
    # Its own rules only let the person in front of the PC do this, so it has to come from the desktop.
    drive() { desk "rm -f ~/answer; niri msg action spawn-sh -- 'python3 -I /usr/share/myos/erase-drive.py $1 >~/answer.new 2>~/answer.err; mv ~/answer.new ~/answer'"; wait_for 60 vm "cat ~/answer" >/dev/null; vm "cat ~/answer; cat ~/answer.err >&2"; }
    says() { local answer; answer=$(drive "$1"); echo "$answer"; jq -e "$2" <<<"$answer"; }
    check "Only the stick is on the list, no drive inside the PC" says list '.drives | length == 1 and .[0].names == ["HOLIDAY"]'
    dev=$(drive list | jq -r '.drives[0] | "\(.device) \(.seq)"'); echo "stick: $dev" >>"$out/log.txt"
    check "It says what is on the stick" says "what ${dev% *}" '.names == ["beach.txt"]'
    check "Looking leaves the stick closed" vm "! findmnt ${dev% *}1"
    check "A drive inside the PC is refused" says "erase /dev/vdb 0 any USB" '.end == "gone"'
    check "Another stick in the same place is refused" says "erase ${dev% *} 99999 any USB" '.end == "gone"'
    vm "gio mount -d ${dev% *}1; systemd-run --user --unit=user-of-it sleep 600; f=\$(findmnt -no TARGET ${dev% *}1); systemctl --user stop user-of-it; systemd-run --user --unit=user-of-it2 --working-directory=\"\$f\" sleep 600" >>"$out/log.txt" 2>&1
    check "It stops when a program uses the stick" says "erase $dev any USB" '.end == "busy"'
    check "And nothing is lost then" vm "systemctl --user stop user-of-it2; grep secret-of-the-sea \"\$(findmnt -no TARGET ${dev% *}1)/beach.txt\""

    desk "niri msg action spawn -- gtk-launch org.myos.erase"
    check "Its window opens" wait_for 20 window_open "org.myos.welcome"
    sleep 4; photo erase-1; keys down ret; sleep 5; photo erase-2
    check "Nothing is erased before someone says so" vm "lsblk -no LABEL ${dev% *}1 | grep HOLIDAY"
    keys tab ret; sleep 1
    check "The button erases it" wait_for 60 vm "lsblk -no FSTYPE,LABEL ${dev% *}1 | tee /dev/stderr | grep -x 'exfat *USB'"
    sleep 4; photo erase-3
    keys tab tab ret
    check "It can be opened right away" wait_for 20 desk "niri msg --json windows | jq -e 'any(.app_id | test(\"unar\"))'"
    sleep 2; photo erase-4
    check "It is empty, and files can be put on it" vm "f=\$(findmnt -no TARGET ${dev% *}1); ls -A \"\$f\"; [ -z \"\$(ls -A \"\$f\")\" ] && echo new >\"\$f/new.txt\""
    close_all
    check "No second message about it" vm "! systemctl --user list-units --no-legend 'myos-stick@*' | grep running && ! pgrep -af '[n]otify-send.*USB'"
    check "The other kind, for old TVs and cars" says "erase $dev old Música" '.end == "done" and .name == "MUSICA"'
    check "It is what those can read" vm "lsblk -no FSTYPE,FSVER,LABEL,PARTTYPE ${dev% *}1 | tee /dev/stderr | grep -E '^vfat +FAT(16|32) +MUSICA +0xc'"
    monitor "device_del full"; sleep 3
    monitor "device_add usb-storage,id=empty,drive=empty,bus=usb3.0,removable=on"; sleep 5
    dev=$(drive list | jq -r '.drives[0] | "\(.device) \(.seq)"')
    check "A stick with nothing at all on it works again" says "erase $dev any" '.end == "done"'
    save erase.txt root "lsblk -o PATH,TRAN,RM,RO,SIZE,FSTYPE,LABEL,PARTTYPE,MOUNTPOINTS; journalctl -b --no-pager -u udisks2 | tail -40; journalctl --user -M tester@ -b --no-pager | grep -i -E 'erase|stick' | tail -20"
}

test_no_3d() { # a virtual machine without 3D graphics, which the desktop cannot use
    graphics=virtio-vga start_modern_vm
    no_background_downloads
    check "Without 3D graphics, the PC notices that there is no picture" wait_for 120 root 'journalctl -b -u myos-check-picture --no-pager | grep "No picture"'
    sleep 20; photo no-3d # long enough for something else to write over it
    check "It explains that on the screen, instead of staying black" root 'cat /dev/vcs8 | fold -w "$(stty -F /dev/tty8 size | cut -d" " -f2)"; [ "$(cat /sys/class/tty/tty0/active)" = tty8 ] && grep -q "3D acceleration" /dev/vcs8'
    # The memory of the console can hold text that nobody sees. So measure the picture: several lines, not one.
    check "That text can really be seen" bash -c 'h=$(identify -format %h "$1"); echo "$h pixels high"; ((h > 100))' - "$out/no-3d.png"
    save no-3d.txt root "journalctl -b -u greetd -u myos-check-picture --no-pager | tail -40; ls -l /dev/dri; grep . /sys/class/drm/*/status"
}

test_desktop() {
    truncate -s 64M "$out/stick.img" # an empty USB stick
    truncate -s 64M "$out/second.img" # a second drive, healthy until we say otherwise
    start_modern_vm -drive if=none,id=second,format=raw,file="$out/second.img" -device nvme,id=second,serial=test,drive=second \
        -device qemu-xhci,id=usb3 -device usb-storage,bus=usb3.0,drive=stick \
        -drive if=none,id=stick,format=raw,file="$out/stick.img"
    note "Starts up" "✅ pass"
    check "Login screen is running" login_ready
    sleep 10; photo 1-login
    no_background_downloads
    check "Keyboard layout can be changed" root "localectl set-x11-keymap pt"
    first_login=yes check "Desktop, bar and menus start" log_in
    welcomed=.local/state/myos/welcomed
    check "The welcome window opens at the first login, and nothing else" wait_for 60 desk "niri msg --json windows | jq -e 'map(.app_id) == [\"org.myos.welcome\"]'"
    sleep 5; check "Its title bar is dark, like the rest" bright 2a-welcome "< 0.35" 200x14+200+108; vm "[ ! -e $welcomed ]"
    save welcome.txt desk "/usr/libexec/myos/welcome info; niri msg outputs; niri msg windows; journalctl --user -u myos-welcome --no-pager"
    keys right ret; sleep 3; photo 2b-welcome-picked
    check "Picking a window style there works" vm "grep 'open-floating true' ~/.config/niri/myos-windows.kdl"
    keys tab tab tab ret; sleep 1 # past the other style and "Easier to see and use", to "Next"
    # A screen that can go faster gets its own page: one button per speed, then "Leave it".
    for n in $(desk "/usr/libexec/myos/welcome info" | jq '.screens[].options | length'); do
        # shellcheck disable=SC2046
        keys down $(yes tab | head -n "$n") ret
    done
    photo 2c-welcome-end; keys down ret
    check "The welcome window closes and will not come back" wait_for 20 desk "[ -e $welcomed ] && niri msg --json windows | jq -e 'length == 0'"
    desk "myos windows tiling" >>"$out/log.txt" 2>&1
    check "Desktop settings are valid" vm "niri validate"
    check "Desktop uses our settings" vm "grep -q /usr/share/myos/niri/defaults.kdl ~/.config/niri/config.kdl"
    check "Desktop uses the chosen keyboard layout" desk "niri msg --json keyboard-layouts | grep -q Portuguese"
    check "Num Lock is on after logging in" vm "grep . /sys/class/leds/*::numlock/brightness | tee /dev/stderr | grep -q ':\?1$' && grep -w numlock ~/.config/niri/dms/input.kdl"
    desk "dms ipc call settings set keyboardNumlock false" >/dev/null; sleep 3
    check "And its switch in Settings is a real one" vm "test -s ~/.config/niri/dms/input.kdl && ! grep -rw '^ *numlock' ~/.config/niri /usr/share/myos/niri && niri validate"
    desk "dms ipc call settings set keyboardNumlock true" >/dev/null
    save desktop-settings.txt vm "ls -laR ~/.config/niri ~/.config/dms; cat ~/.config/niri/config.kdl"
    sleep 60; photo 2-desktop

    idle_memory; note "Memory in use with nothing open (limit: $memory_limit MB)" "$(cat "$out/ram.txt") MB"
    check "With nothing open it needs less than $memory_limit MB" test "$(cat "$out/ram.txt")" -lt "$memory_limit"
    save ram-by-program.txt root "free -m; for p in /proc/[0-9]*; do awk -v n=\$(tr '\0' ' ' < \$p/cmdline 2>/dev/null | cut -c1-60 | tr ' ' '_') '/^Pss:/{print int(\$2/1024), n}' \$p/smaps_rollup 2>/dev/null; done | sort -rn | head -40; grep -E 'Slab|SUnreclaim|Shmem:|PageTables|KernelStack|Percpu|AnonPages|VmallocUsed|MemFree|MemAvailable|Cached' /proc/meminfo; df -h -t tmpfs; du -xh --max-depth=2 /run /run/user/1000 /tmp /dev/shm | sort -h | tail -20; cat /proc/zoneinfo | grep -E 'Node|min |low |high |managed|protection'; ls /sys/kernel/debug/dri 2>/dev/null"

    check "The PC knows that it shows a picture" root 'journalctl -b -u myos-check-picture --no-pager; test -e /var/lib/myos/picture-seen && /usr/libexec/myos/has-picture'
    check "Nothing failed to start" vm 'f=$(systemctl --failed --no-legend --plain); u=$(systemctl --user --failed --no-legend --plain); echo "$f $u"; [ -z "$f$u" ]'
    # This test switches sshd on for itself, only while running. So look for anything that would
    # switch it on permanently. The build also stops if the image has it enabled.
    check "No remote login by default" vm 'f=$(find /etc/systemd/system /usr/lib/systemd/system -path "*.wants/*" -name "sshd.s*"); echo "$f"; [ -z "$f" ]'
    check "Never restarts by itself for updates" vm '[ "$(systemctl is-enabled bootc-fetch-apply-updates.timer)" = masked ]'
    check "Nothing looks up where this PC is" vm '[ "$(systemctl is-enabled geoclue.service)" = masked ] && ! pgrep -a geoclue'
    # Two ways it can fill memory: by unpacking itself (54 MB), and by copying files whose date it does not trust (17 MB).
    # What stays is about 13 MB of prepared files, which it would otherwise make again and keep to itself.
    check "The desktop does not keep its files in memory" vm 'du -xh --max-depth=2 /run/user/1000 2>/dev/null | sort -h | tail -5; pgrep -af "dms qs -p /run/myos/desktop" && [ ! -e /run/user/1000/dms-shell ] && n=$(find /run/user/1000/quickshell/vfs/*/qs -type f | wc -l) && echo "$n copies" && [ "$n" -lt 100 ]'
    check "Sound system is running" vm "systemctl --user is-active wireplumber.service"
    save open-ports.txt root "ss -tulpnH"
    # Anything listening beyond this PC itself. Port 22 is this test's own way in.
    check "Nothing listens on the network" root 'f=$(ss -tulnH | grep -vE "127\.0\.0\.|\[::1\]|:22 |:68 |:546 "); echo "$f"; [ -z "$f" ]'
    check "No popup covers the first start" desk "niri msg --json windows | jq -e 'length == 0'"

    # The Windows key, alone and together with others.
    menu_open() { desk "niri msg --json layers | jq -e 'any(.namespace | test(\"^dms:(spotlight|launcher)$\"))'"; }
    no_menu() { ! menu_open >/dev/null; }
    check "The app menu is closed before" no_menu
    keys meta_l; check "The Windows key alone opens the app menu" wait_for 10 menu_open; sleep 3; photo 3-open-an-app
    keys meta_l; check "And closes it" wait_for 10 no_menu
    keys meta_l-a; sleep 2; check "Not together with another key" no_menu; keys meta_l-a; sleep 1
    vm "mkdir -p /run/user/1000/myos; touch /run/user/1000/myos/playing"; keys meta_l; sleep 3
    check "Not while a game runs" no_menu; vm "rm /run/user/1000/myos/playing"
    desk "niri msg action spawn -- foot"; sleep 3; keys meta_l-d
    here() { desk "niri msg --json workspaces | jq -e '.[] | select(.is_focused) | .active_window_id $1 null'"; }
    check "The Windows key and D show the desktop" wait_for 5 here ==; keys meta_l-d; check "And the windows again" wait_for 5 here !=; close_all
    keys meta_l-s; sleep 2; photo 3c-search; check "The Windows key and S search" desk "niri msg --json layers | tee /dev/stderr | jq -e 'any(.[]; .namespace | test(\"spotlight|popout\"))'"; keys esc; sleep 1
    keys meta_l-g; check "The Windows key and G open the games" wait_for 15 desk "niri msg --json focused-window | tee /dev/stderr | jq -e '.title | test(\"Games\")'"; close_all
    keys meta_l-pause; check "The Windows key and Pause tell about this PC" wait_for 15 desk "niri msg --json windows | tee /dev/stderr | jq -e 'any(.[]; .title | test(\"onitor\"))'"; sleep 2; photo 3d-about; close_all
    keys meta_l-p; check "The Windows key and P open the settings for the screens" wait_for 15 desk "niri msg --json focused-window | tee /dev/stderr | jq -e '.title | test(\"etting\")'"
    sleep 3; photo 3b-screens; keys meta_l-i; sleep 2; close_all
    save windows-key.txt root "systemctl status myos-windows-key --no-pager; p=\$(systemctl show -P MainPID myos-windows-key); grep -E 'Pss|Private' /proc/\$p/smaps_rollup; cat /proc/\$p/schedstat; ls -l /proc/\$p/fd"
    # It sees every key, so nothing may come out of it: no network in there, and nothing it could write to.
    check "The program for the Windows key can pass nothing on" root 'p=$(systemctl show -P MainPID myos-windows-key); set -x
        [ "$p" -gt 0 ] && [ "$(nsenter -n -t "$p" ip -o link | grep -vc " lo:")" = 0 ] && grep -x "CapEff:.0000000000000000" "/proc/$p/status" && ! nsenter -m -t "$p" touch /etc/x'
    check "Settings app opens" desk "dms ipc call settings focusOrToggle"; sleep 6; photo 4-settings
    desk "dms ipc call settings focusOrToggle"; sleep 2
    desk "niri msg action spawn -- foot; niri msg action spawn -- thunar"; sleep 8; photo 5-apps
    check "Terminal opens" window_open foot
    check "File manager opens" window_open thunar
    check "Its title is the name of the folder" desk "niri msg --json windows | jq -r '.[] | select(.app_id | test(\"hunar\")) | .title' | tee /dev/stderr | grep -x tester"
    # The empty part of its window, on the right half of the screen: 0 is black, 1 is white.
    check "File manager is dark, like the rest" bright 5-apps "< 0.35"
    check "So is the title bar of the terminal" bright 5-apps "< 0.35" 300x10+150+56
    check "The house in its side bar can be seen" bright 5-apps "> 0.7" 22x20+660+212 maxima
    desk "dms ipc call theme light" >>"$out/log.txt" 2>&1
    check "It follows a change to light" wait_for 30 bright 5b-apps-light "> 0.6"
    desk "niri msg action spawn -- /usr/libexec/myos/welcome fresh"
    check "Our own windows are light then too" wait_for 30 bright 5b-ours-light "> 0.85" 200x60+500+560
    desk "niri msg --json windows | jq '.[] | select(.app_id == \"org.myos.welcome\").id' | xargs -r -n 1 niri msg action close-window --id"
    desk "dms ipc call theme dark" >>"$out/log.txt" 2>&1
    check "And back to dark" wait_for 30 bright 5c-apps-dark "< 0.35"
    click 1227 64
    check "Apps have a button that makes their window big" wait_for 10 desk "niri msg --json focused-window | jq '.layout.window_size[0]' | tee /dev/stderr | xargs test 1200 -le"
    sleep 2; photo 5d-app-big; desk "niri msg action maximize-window-to-edges"; sleep 1
    check "Switch to floating windows" desk "myos windows floating && niri validate"
    desk "niri msg action spawn -- foot --app-id floaty"
    check "New windows really float" wait_for 20 desk "niri msg --json windows | jq -e 'any(.app_id == \"floaty\" and .is_floating)'"
    save windows.txt desk "niri msg windows"; photo 6-floating
    check "Switch back to tiling" desk "myos windows tiling && niri validate"
    check "Every entry in the app menu opens something" every_entry_opens
    # A program that fills the screen and hangs, like a game does.
    desk "niri msg action spawn -- foot --app-id hangs --fullscreen"; sleep 3; vm "pkill -STOP -f 'app-id [h]angs'"
    keys ctrl-alt-delete
    check "Ctrl+Alt+Delete opens help, also over a full screen program that hangs" wait_for 15 desk "niri msg --json focused-window | tee /dev/stderr | jq -e '.title == \"Fix a problem\"'"
    sleep 4; photo 6a-fix-a-problem; keys esc; sleep 1; keys ctrl-shift-esc
    check "Ctrl+Shift+Escape opens the task manager" wait_for 15 desk "niri msg --json focused-window | tee /dev/stderr | jq -e '.title | test(\"Monitor|Process\")'"
    sleep 3; photo 6b-task-manager; keys ctrl-shift-esc; vm "pkill -KILL -f 'app-id [h]angs'"
    in_documents() { vm 'for p in $(pgrep -u tester bash); do readlink "/proc/$p/cwd"; done | grep -x /var/home/tester/Documents'; }
    then_check=in_documents check "Open Terminal Here in the file manager" opens_window "$(vm "grep -o '<command>.*</command>' /etc/xdg/Thunar/uca.xml | head -n 1" | sed 's/<[^>]*>//g; s|%f|/var/home/tester/Documents|')"
    check "Status command works" root "myos status"
    check "No update message at the very first login" vm "[ \"\$(cat ~/.local/state/myos/news-seen)\" = \"\$(grep -m1 -oE '^[0-9]+' /usr/share/myos/whats-new)\" ] && ! journalctl --user -u myos-update-notice --no-pager | grep -i fail"
    save system.txt root "bootc status; swapon --show; zramctl; sysctl vm.swappiness vm.page-cluster vm.dirty_ratio vm.max_map_count; head /sys/block/sd*/bdi/{strict_limit,max_bytes}"
    check "The PC does not report itself to Fedora" vm '[ "$(systemctl is-enabled rpm-ostree-countme.timer; systemctl is-active rpm-ostree-countme.timer rpm-ostree-countme.service)" = "$(printf "masked\ninactive\ninactive")" ]'
    check "Memory settings are active" vm '[ "$(sysctl -n vm.swappiness vm.page-cluster vm.dirty_ratio vm.max_map_count | xargs)" = "150 0 10 2147483642" ] && grep -q "\[zstd\]" /sys/block/zram0/comp_algorithm'
    check "Copying to a USB stick cannot fill the memory" vm 'grep -x 1 /sys/block/sda/bdi/strict_limit && [ "$(cat /sys/block/sda/bdi/max_bytes)" -le 17000000 ]'
    # A shorter wait at shutdown must not cut off the service that finishes an update.
    check "Shutdown is quick, but updates get their time" vm '[ "$(systemctl show -P DefaultTimeoutStopUSec) $(systemctl show -P TimeoutStopUSec ostree-finalize-staged.service)" = "10s 5min" ]'
    # The default name is not personal, so give this PC a name that is.
    root "hostnamectl set-hostname marias-laptop"
    check "Problem report is saved" vm "myos report && test -s ~/Documents/myos-problem-report.txt"
    save problem-report.txt vm "cat ~/Documents/myos-problem-report.txt"
    # "tester" is the user, 10.0.2 the network, 52:54:00 the network card.
    check "Problem report has no personal details" vm 'f=~/Documents/myos-problem-report.txt; grep -q "^== Errors since" $f && ! grep -n -i -E "tester|10\.0\.2\.|52:54:00|$(hostname | cut -d. -f1)|$(cat /etc/machine-id)" $f'
    save start-time.txt vm "systemd-analyze; systemd-analyze blame --no-pager | head -25; systemd-analyze --user blame --no-pager | head -10"

    # Any other size the pretend screen has will do.
    mode="niri msg --json outputs | jq -r '.[] | .modes[.current_mode] | \"\(.width)x\(.height)@\(.refresh_rate / 1000)\"'"
    before=$(desk "$mode"); screen_name=$(desk "niri msg --json outputs | jq -r '.[].name'")
    other=$(desk "niri msg --json outputs | jq -r '.[] | .modes[.current_mode] as \$now | [.modes[] | select(.width != \$now.width and .width >= 1024)][0] | \"\(.width)x\(.height)@\(.refresh_rate / 1000)\"'")
    try="/usr/libexec/myos/welcome try-screen '$screen_name' '$other'"
    printf 'screen %s: %s, other: %s\n' "$screen_name" "$before" "$other" >>"$out/log.txt"
    check "A new screen speed goes back by itself without an answer" desk "(sleep 30 | $try) & sleep 5; $mode | grep -xF '$other' && sleep 17 && $mode | grep -xF '$before'"
    check "And everything has its normal size again" desk "niri msg --json outputs | jq -e 'all(.[]; .logical.scale == 1)'"
    check "A new screen speed stays when someone keeps it" desk "echo keep | $try && sleep 2 && $mode | grep -xF '$other' && niri validate && grep -F '$other' ~/.config/niri/dms/outputs.kdl"
    desk ": > ~/.config/niri/dms/outputs.kdl; niri msg action load-config-file; sleep 1; niri msg output $screen_name mode auto; niri msg output $screen_name mode auto" >>"$out/log.txt"; sleep 3

    look="systemctl --user start myos-drive-notice.service"; told=.local/state/myos/drives
    check "The drives are looked at regularly" vm "systemctl --user is-active myos-drive-notice.timer"
    check "Healthy drives with space give no warning" vm "$look; ls -A $told; [ -z \"\$(ls -A $told)\" ]"
    # Bit 2: "NVM subsystem reliability has been degraded".
    monitor "qom-set /machine/peripheral/second smart_critical_warning 4"
    save drives.txt root 'd=$(busctl tree --list org.freedesktop.UDisks2 | grep /drives/.*NVMe); busctl call org.freedesktop.UDisks2 "$d" org.freedesktop.UDisks2.NVMe.Controller SmartUpdate "a{sv}" 0; for d in $(busctl tree --list org.freedesktop.UDisks2 | grep /drives/.); do echo "== $d"; busctl introspect --no-pager org.freedesktop.UDisks2 "$d" | grep -i -E "smart|model"; done; cat /sys/fs/btrfs/*/devinfo/*/error_stats; df -BM /var/home'
    check "A drive that says it is failing gives a warning" vm "$look; ls -A $told | grep '^failing-'"
    sleep 2; photo 7-failing-drive
    desk "dms ipc call notifications clearAll" >/dev/null # so the next message is alone on the screen
    vm 'read -r size free < <(df --output=size,avail -BM ~ | tail -1 | tr -d M); fallocate -l $((free - size / 15))M ~/big; df -BM ~' >>"$out/log.txt" 2>&1
    check "An almost full drive gives a warning" vm "$look; ls -A $told | grep -x space-low"
    sleep 5; photo 7b-almost-full; click 1114 115
    check "Its button opens the window that helps" wait_for 20 window_open "org.myos.welcome"
    sleep 7; photo 7c-make-room
    check "It finds what fills the drive" vm "python3 -I /usr/share/myos/make-room.py look | tee /dev/stderr | jq -e '.files[0].name == \"big\" and .whole'"
    vm "python3 -I /usr/share/myos/make-room.py delete ~/big"; close_all
    check "Deleting puts it in the bin first" vm "ls -la ~/.local/share/Trash/files/big && [ ! -e ~/big ]"
    desk "niri msg action spawn -- gtk-launch org.myos.room"; wait_for 20 window_open "org.myos.welcome"; sleep 7
    # The bin is the biggest now, so it comes first. Pressed once, it only asks.
    keys tab ret; sleep 1; photo 7d-empty-the-bin
    check "The bin is not emptied without asking" vm "ls ~/.local/share/Trash/files/big"
    keys ret
    check "Emptying it makes room" wait_for 40 vm "sync; [ ! -e ~/.local/share/Trash/files/big ] && df --output=avail -BG ~ | tail -1 | tee /dev/stderr | awk '{exit !(\$1 + 0 >= 4)}'"
    sleep 4; photo 7e-room-again; close_all
    check "Space again: the warning is forgotten" wait_for 60 vm "$look; ! ls -A $told | grep space"

    check "Low-memory protection is on" vm "systemctl is-active systemd-oomd && swapon --show --noheadings | grep zram"
    check "It would close a program, never the desktop" vm "systemctl --user show -P ManagedOOMPreference niri.service | grep -x omit && systemctl --user show -P ManagedOOMPreference dms.service | grep -x avoid"
    # An app that eats memory until something stops it. The desktop has to survive that.
    desk "systemd-run --user --collect --unit=hog python3 -c 'a=[]
while True: a.append(b\"x\" * 20000000)'" >>"$out/log.txt" 2>&1
    check "An app that eats all memory gets closed" wait_for 180 vm "! systemctl --user is-active -q hog"
    check "The desktop survives it" vm "systemctl --user is-active niri.service && systemctl --user is-active dms.service && systemctl --user show -P NRestarts dms.service | grep -x 0"
    save low-memory.txt root "journalctl -b --no-pager | grep -i -E 'oom|killed process' | tail -20"
}

test_windows() { # a Windows program, which also tries to steal a planted secret
    start_modern_vm
    login_ready; no_background_downloads
    check "Desktop starts for the Windows test" log_in
    vm "mkdir -p ~/.ssh ~/Documents ~/Games/canary; echo SECRET > ~/.ssh/id_test; echo SECRET > ~/Documents/private.txt; mkdir -p ~/'Windows files'; echo hi > ~/'Windows files/for the program.txt'"
    scp "${ssh_opts[@]}" -P "$port" results/canary.exe tester@127.0.0.1:Games/canary/ >>"$out/log.txt" 2>&1
    desk "systemd-run --user --collect --unit=canary -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Games/canary/canary.exe" >>"$out/log.txt" 2>&1
    # The first time takes minutes, so people click again.
    sleep 6
    check "Clicking again while it gets ready gives an answer, and does no harm" desk "systemd-run --user --wait --pipe --collect -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Games/canary/canary.exe 2>&1 | grep 'no need to click again'"
    # Wait until it worked, or until it gave up.
    wait_for 900 vm "grep -qs ran=yes ~/Games/canary/result.txt || ! systemctl --user is-active -q canary"
    check "A Windows program runs" vm "grep -q ran=yes ~/Games/canary/result.txt"
    sleep 5; photo windows-app
    check "Its window has a picture in the dock" desk 'id=$(niri msg --json windows | jq -r "map(select(.title | test(\"Windows app\")))[0].app_id"); echo "$id"; ls "/usr/share/icons/hicolor/scalable/apps/$id.svg"'
    vm "cat ~/Games/canary/result.txt" >"$out/canary.txt" 2>/dev/null
    check "It cannot read private files" bash -c "grep -q own_folder=readable $out/canary.txt && grep -q blocked $out/canary.txt && ! grep -q STOLEN $out/canary.txt"
    check "What it saves is in the folder Windows files, and what is there it can open" bash -c "grep windows_files=readable $out/canary.txt && $(declare -f vm); $(declare -p ssh_opts port); vm \"grep saved ~/'Windows files/from the program.txt'\""
    # Its own folder, but not when that is the folder with all downloads. That has another name in every language.
    vm "mkdir -p ~/Transferências; echo 'XDG_DOWNLOAD_DIR=\"\$HOME/Transferências\"' >> ~/.config/user-dirs.dirs; xdg-user-dir DOWNLOAD; cp ~/Games/canary/canary.exe ~/Transferências/" >>"$out/log.txt" 2>&1
    T=300 desk "systemd-run --user --wait --collect --unit=download -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Transferências/canary.exe" >>"$out/log.txt" 2>&1
    save downloads.txt vm "journalctl --user -u download --no-pager -o cat | tail -40; ls -la ~/Transferências ~/.local/share/myos/windows/apps"
    check "It gets nothing of the download folder but itself" vm '[ "$(ls -d ~/.local/share/myos/windows/apps/canary-* | wc -l)" = 2 ] && [ "$(ls ~/Transferências)" = canary.exe ]'
    # The other kind of installer that Windows has. Also with a space in its name.
    vm "mkdir -p ~/'My installers'"; vm "cat > ~/'My installers/my installer.msi'" <results/installer.msi
    T=300 desk "systemd-run --user --wait --collect --unit=msi -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe \"\$HOME/My installers/my installer.msi\"" >>"$out/log.txt" 2>&1
    check "An .msi installer installs its program" vm 'journalctl --user -u msi --no-pager -o cat | tail -20; ls -la ~/.local/share/myos/windows/apps/my-installer-*/prefix/drive_c/"Program Files (x86)"/Canary/canary.exe'
    # And then people look for it in the app menu, like any other app. The name has a sign in it that menus trip over.
    check "It is in the app menu, with its own icon" vm 'cat ~/.local/share/applications/myos-windows-*; e=$(grep -lx "Name=Baldur.s Canary" ~/.local/share/applications/myos-windows-*.desktop) && test -s "$(sed -n "s/^Icon=//p" "$e")"'
    desk "dms ipc call spotlight toggle"; sleep 3; keys b a l d u r; sleep 3; photo app-menu; keys ret
    check "It opens from the app menu" wait_for 90 desk "niri msg --json windows | jq -e 'any(.title == \"Windows app test\")'"
    photo from-app-menu; vm "pkill -f '[c]anary.exe'"; sleep 3
    check "It leaves the app menu when it is uninstalled" vm 'cd ~/.local/share/myos/windows/apps/my-installer-*/ && find . -name "*.lnk" -delete && python3 -I /usr/share/myos/windows-menu.py "$PWD"; ! ls ~/.local/share/applications/myos-windows-*'
    # Known malware. The list gets one line more, which finds a harmless program of ours.
    check "The list of known malware comes by itself" wait_for 400 root "test -s /var/lib/myos/malware/list.yar"
    vm "cat >/tmp/pretend.yar" <tests/pretend-malware.yar
    root "cat /tmp/pretend.yar >>/var/lib/myos/malware/list.yar; tail -n 3 /var/lib/myos/malware/list.yar"
    vm "xdg-user-dir DOWNLOAD; cp ~/Games/canary/canary.exe ~/'Transferências/Free game.exe'; echo 'PRETEND MALWARE FOR THE TEST' >>~/'Transferências/Free game.exe'" >>"$out/log.txt" 2>&1
    desk "niri msg action spawn -- myos-run-exe \"\$HOME/Transferências/Free game.exe\""
    check "Known malware does not open, and a window says why" wait_for 30 window_open "org.myos.welcome"
    sleep 4; photo malware-1; keys left left ret; sleep 2; photo malware-2-more
    check "Nothing of it ran" vm '! ls -d ~/.local/share/myos/windows/apps/Free-game* 2>/dev/null'
    keys left left ret
    check "It opens anyway, two clicks later" wait_for 90 desk "niri msg --json windows | jq -e 'any(.title == \"Windows app test\")'"
    check "Fix a problem closes all Windows programs at once" desk "/usr/libexec/myos/repair stuck; niri msg --json windows | jq -e 'any(.title == \"Windows app test\") | not' && ! pgrep -af '[Ff]ree game.exe|[w]ineserver|^bwrap'"
    desk "niri msg action spawn -- /usr/libexec/myos/welcome check \"\$HOME/Games\""
    wait_for 20 window_open "org.myos.welcome"; sleep 8; photo malware-3-folder; keys esc
    save malware.txt root "journalctl -b -u myos-malware-list --no-pager | tail; ls -la /var/lib/myos/malware; systemd-analyze security myos-malware-list --no-pager | tail -3"
    save malware-check.txt vm "systemd-run --user --wait --pipe --collect python3 -I /usr/share/myos/malware.py look ~/Games /usr/bin/niri; cat ~/.local/state/myos/checked.json; journalctl --user -b --no-pager | grep -i 'malware\|check.qml' | tail -20"
    # An Xbox controller on a cable, and most others for PCs, which pretend to be one.
    vm "cat > ~/pretend-controller.py" <tests/pretend-controller.py
    root "modprobe vhci-hcd; systemd-run --collect --unit=controller python3 -I /var/home/tester/pretend-controller.py" >>"$out/log.txt" 2>&1
    check "An Xbox controller works when it is plugged in" wait_for 20 vm 'for e in /dev/input/by-id/*Pretend*-event-joystick; do ls -laL "$e"; test -r "$e" && test -w "$e" && exit; done; exit 1'
    check "Steam may use controllers" vm 'getfacl -p /dev/uinput; test -w /dev/uinput'
    vm "cat > ~/Games/canary/controller.exe" <results/controller.exe
    T=200 desk "systemd-run --user --wait --collect --unit=pad -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Games/canary/controller.exe controller.txt" >>"$out/log.txt" 2>&1
    check "Windows games see the controller and its buttons" vm "cat ~/Games/canary/controller.txt; grep -q '^a=pressed' ~/Games/canary/controller.txt"
    save controller.txt root "journalctl -b -k --no-pager | grep -i -E 'xpad|x-box|vhci' | tail; journalctl -b -u controller --no-pager | tail; grep -B1 -A8 -i x-box /proc/bus/input/devices; journalctl _SYSTEMD_USER_UNIT=pad.service --no-pager -o cat | tail -40"
    # A window is one thing. Drawing like a game goes through Vulkan, and needs a driver for that kind of program.
    for bits in 64 32; do
        scp "${ssh_opts[@]}" -P "$port" "results/draw$bits.exe" tester@127.0.0.1:Games/canary/ >>"$out/log.txt" 2>&1
        desk "systemd-run --user --collect --unit=draw$bits -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Games/canary/draw$bits.exe draw$bits.txt" >>"$out/log.txt" 2>&1
        wait_for 240 vm "grep -qsx end ~/Games/canary/draw$bits.txt || ! systemctl --user is-active -q draw$bits"
        check "A $bits-bit Windows game can draw with DirectX 11" vm "cat ~/Games/canary/draw$bits.txt; grep -qx dx11=drawn ~/Games/canary/draw$bits.txt"
        check "A $bits-bit Windows game can draw with DirectX 12" vm "grep -qx dx12=drawn ~/Games/canary/draw$bits.txt"
        save "draw$bits.log" vm "cat ~/Games/canary/draw$bits.txt; journalctl --user -u draw$bits --no-pager -o cat | tail -60"
    done
    save windows-app.log vm "journalctl --user -u canary --no-pager -o cat | tail -200; du -sh ~/.local/share/myos/windows/*; ls -la ~/.local/share/myos/windows/master; df -h /var /tmp"
}

test_apps() { # the web browser and app store that install on first start
    start_modern_vm
    login_ready
    root "localectl set-locale LANG=pt_PT.UTF-8" # folders and apps have other names then
    check "Desktop starts for the apps test" log_in
    check "Until Firefox is there, its place says so" vm "grep -x X-Myos-Waiting=true ~/.local/share/applications/org.mozilla.firefox.desktop"
    desk "niri msg action close-window; niri msg action spawn -- gio launch ~/.local/share/applications/org.mozilla.firefox.desktop"; sleep 5; photo apps-on-their-way
    check "Firefox, the app store and the basic apps install by themselves" wait_for 600 vm "test -e /var/lib/myos/first-boot-done"
    check "Then the real one takes that place" wait_for 20 vm "! ls ~/.local/share/applications | grep -E 'firefox|Bazaar'"
    sleep 3; photo apps-are-there
    # The worst moment of all: the first day, right after more than a gigabyte of apps was written.
    close_all; sleep 20; idle_memory
    note "Memory in use on the first day, after the apps came (limit: $memory_limit MB)" "$(cat "$out/ram.txt") MB"
    check "On the first day it needs less than $memory_limit MB too" test "$(cat "$out/ram.txt")" -lt "$memory_limit"
    check "They come from Flathub, the only app source" vm '[ "$(flatpak remotes --columns=name | xargs)" = flathub ] && [ "$(flatpak info --show-origin org.mozilla.firefox)" = flathub ]'
    save flatpak.txt root "flatpak list; flatpak remotes --show-details; systemctl status myos-first-boot.service --no-pager; journalctl -u myos-first-boot.service --no-pager | tail -40; df -h /var"
    desk "niri msg action spawn -- flatpak run org.mozilla.firefox about:blank"
    check "Firefox opens" wait_for 60 window_open firefox
    sleep 10; photo firefox
    # Firefox greets people first. Until they press "Continue", everything else opens behind that.
    click 640 387; sleep 4; photo firefox-greeted; keys esc; sleep 1

    # Open files the way a double-click does. The file names must reach the app, not just start it.
    vm "mkdir -p ~/Pictures ~/Documents; echo 'It opens.' > ~/Documents/my-note.txt; cd ~/Documents && python3 -m zipfile -c my-files.zip my-note.txt"
    convert -size 640x400 gradient:steelblue-orange png:- | vm "cat > ~/Pictures/my-photo.png"
    # The file manager asks the app over the bus. "xdg-open" does not, so it also worked when a real double-click did not.
    double_click() { desk "niri msg action spawn -- gio open \"\$HOME/$1\""; }
    title_is() { desk "niri msg --json windows | jq -e 'any((.app_id // \"\" | test(\"$1\")) and (.title // \"\" | test(\"$2\")))'"; }
    # A web page and a file on the build machine.
    local site="http://10.0.2.2:$((8200 + number))" web
    mkdir -p "$out/web"; echo '<title>The link works</title><h1>Hello.</h1>' >"$out/web/page.html"; head -c 123456 /dev/urandom >"$out/web/my-download.zip"
    (cd "$out/web" && exec python3 -m http.server "${site##*:}") >"$out/web.log" 2>&1 & web=$!
    desk "niri msg action spawn -- xdg-open $site/page.html"
    check "A link opens in Firefox" wait_for 60 title_is firefox "The link works"
    keys ctrl-s; sleep 5; photo save-as; keys ret
    check "Save as works" wait_for 20 vm 'ls "$(xdg-user-dir DOWNLOAD)" | grep "The link works"'
    desk "niri msg action spawn -- xdg-open $site/my-download.zip"
    check "A download lands in the download folder" wait_for 40 vm 'f=$(xdg-user-dir DOWNLOAD)/my-download.zip; ls -la "$f"; [ "$(stat -c %s "$f")" = 123456 ]'
    photo downloaded
    # "Show in folder" in the list of downloads. Browsers and other apps ask for it this way.
    vm "cat > /tmp/show.sh" <<'SH'
gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 --method org.freedesktop.FileManager1.ShowItems \
    "['$(python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).as_uri())' "$(xdg-user-dir DOWNLOAD)/my-download.zip")']" ""
SH
    close_all; desk "bash /tmp/show.sh"
    check "\"Show in folder\" opens the folder of a download" wait_for 20 title_is "[Tt]hunar" "$(vm 'basename "$(xdg-user-dir DOWNLOAD)"')"
    sleep 1; photo show-in-folder
    # Dragging a picture from the file manager onto a web page. Firefox is sealed: it can only read what it is really given.
    convert -size 640x400 xc:magenta png:- | vm "mkdir -p ~/Pictures/drag; cat > ~/Pictures/drag/holiday.png"
    cat >"$out/web/drop.html" <<'HTML'
<title>Drop it here</title><body style="margin:0;height:100vh;background:navy"><script>
addEventListener("dragover", e => e.preventDefault());
addEventListener("drop", async e => { e.preventDefault(); const f = e.dataTransfer.files[0];
    try { document.title = f.name + " has " + (await f.arrayBuffer()).byteLength + " bytes"; } catch (error) { document.title = "Not readable: " + error; } });
</script>
HTML
    close_all; desk "niri msg action spawn -- thunar $(vm 'echo ~/Pictures/drag')"; wait_for 20 title_is "[Tt]hunar" drag
    desk "niri msg action set-column-width 50%; niri msg action spawn -- xdg-open $site/drop.html"
    # The other window is a step to the left of the screen now. Going there and back shows both.
    wait_for 60 title_is firefox "Drop it here"; desk "niri msg action set-column-width 50%; niri msg action focus-column-left"; sleep 1; desk "niri msg action focus-column-right"; sleep 4; photo drag-1-before
    # Its small picture in the file manager is the only thing with that colour.
    read -r x y < <(convert "$out/drag-1-before.png" -alpha off -fuzz 15% -fill black +opaque magenta -trim -format '%[fx:int(page.x+w/2)] %[fx:int(page.y+h/2)]\n' info:); echo "It is at $x $y" >>"$out/log.txt"
    click "$x" "$y" $((x + 8)) $((y + 8)) $((x + 30)) $((y + 30)) 600 400 800 450 900 480 905 485 910 490 915 495 920 500
    check "A picture dragged from the file manager onto a web page arrives" wait_for 10 title_is firefox "holiday.png has $(vm 'stat -c %s ~/Pictures/drag/holiday.png') bytes"
    photo drag-2-after; kill "$web"
    save downloads.txt vm 'xdg-user-dir DOWNLOAD; ls -la "$(xdg-user-dir DOWNLOAD)"'

    double_click Pictures/my-photo.png
    check "A photo opens with a double-click" wait_for 60 title_is Loupe my-photo
    double_click Documents/my-note.txt
    check "A text file opens with a double-click" wait_for 60 title_is TextEditor my-note
    printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%%%EOF\n' | vm "cat > ~/Documents/my-ticket.pdf"
    double_click Documents/my-ticket.pdf
    check "A PDF opens with a double-click" wait_for 60 title_is firefox my-ticket
    double_click Documents/my-files.zip
    check "A zip file opens with a double-click" wait_for 60 title_is "[Rr]oller" my-files
    desk "niri msg action spawn -- flatpak run org.gnome.Calculator; niri msg action spawn -- flatpak run org.gnome.Showtime"
    check "The calculator opens" wait_for 60 window_open Calculator
    check "The video player opens" wait_for 60 window_open Showtime
    # The kind of video and sound a phone makes. The picture is one colour, to find it back on the screen.
    ffmpeg -loglevel error -f lavfi -i color=magenta:s=960x540:r=30 -f lavfi -i sine -t 150 -c:v libx264 -pix_fmt yuv420p -c:a aac "$out/my-video.mp4"
    ffmpeg -loglevel error -f lavfi -i sine -t 60 -c:a libmp3lame "$out/my-song.mp3"
    vm "cat > ~/Documents/my-video.mp4" <"$out/my-video.mp4"; vm "cat > ~/Documents/my-song.mp3" <"$out/my-song.mp3"; rm "$out"/my-*.mp?
    double_click Documents/my-song.mp3
    check "A song opens with a double-click" wait_for 60 window_open Decibels
    sleep 5; photo song
    desk "niri msg --json windows | jq -r '.[] | select(.app_id | test(\"Showtime\")) | .id' | xargs -n1 niri msg action close-window --id"
    wait_for 20 vm "! flatpak ps --columns=application | grep Showtime" # a player that is just closing would swallow the video
    double_click Documents/my-video.mp4
    magenta() { photo video && convert "$out/video.png" -alpha off -fuzz 15% -fill black +opaque magenta -fill white -opaque magenta -format '%[fx:int(mean*100)]' info: | tee -a "$out/log.txt" | awk '{exit !($1 >= 8)}'; }
    check "An MP4 video really plays" wait_for 60 magenta
    # With the shortest wait, instead of the ten minutes people have on battery.
    screen_off_after() { vm "f=~/.config/dms/settings.json; jq .acMonitorTimeout=$1 \$f >/tmp/s && cat /tmp/s >\$f"; }
    check "Without anyone, the screen goes off after half an hour" bash -c "$(declare -f vm desk); $(declare -p ssh_opts port); desk 'dms ipc call settings get acMonitorTimeout' | tee /dev/stderr | grep -x 1800"
    screen_off_after 15; sleep 40
    check "The screen stays on during a film" magenta
    save open-apps.txt desk "niri msg --json windows | jq -r '.[] | [.app_id, .title] | @tsv'"
    sleep 5; photo basic-apps
    desk "niri msg --json windows | jq -r '.[] | select(.app_id | test(\"Showtime\")) | .id' | xargs -n1 niri msg action close-window --id"
    check "Without a film it goes off" wait_for 60 is_off
    screen_off_after 0; keys esc; sleep 3

    # What people do who come from another system: download an app from a website and open it.
    printf '!<arch>\ndebian-binary   1410122664  0     0     100644  4         `\n2.0\n' | vm "cat > ~/Documents/vlc-3.0.20_amd64.deb"
    double_click Documents/vlc-3.0.20_amd64.deb; sleep 5; photo other-system-1
    check "An app for another system says so, and does not open as a zip file" vm "pgrep -af '[n]o-app'"
    click 1114 115
    check "Its button looks for the app in the app store" wait_for 60 window_open Bazaar
    sleep 20; photo other-system-2

    # A letter from someone with Word. There is no office app here until somebody wants one.
    vm "cd ~/Documents && mkdir -p word && echo '<x/>' >word/document.xml && python3 -m zipfile -c letter.docx word"
    desk "niri msg --json windows | jq -r '.[].id' | xargs -r -n1 niri msg action close-window --id"; sleep 2
    double_click Documents/letter.docx; sleep 5; photo no-app-1
    check "A Word document does not open as a zip file" vm "pgrep -af '[n]o-app.*letter.docx'"
    click 1054 159; check "The message leads to an app that opens it" wait_for 60 window_open Bazaar
    sleep 15; photo no-app-2
    # Something that is not on this PC, typed in the app menu.
    close_all; keys meta_l; sleep 3; keys k r i t a; sleep 3; photo menu-more; keys ret
    check "The app menu looks for an app in the store" wait_for 60 window_open Bazaar
    sleep 15; photo menu-store; close_all; keys meta_l; sleep 3; keys k r i t a; sleep 3; keys down ret
    check "And it searches the web" wait_for 60 title_is firefox "[Kk]rita"
    sleep 5; photo menu-web
    # As soon as there is an office app, it gets the file.
    vm 'cat >~/office.sh' <<<'echo "$1" >/tmp/office'
    vm 'mkdir -p ~/.local/share/applications; cd ~/.local/share/applications; cat >office.desktop; update-desktop-database .' <<'END'
[Desktop Entry]
Type=Application
Name=Office
Exec=sh /var/home/tester/office.sh %f
MimeType=application/vnd.openxmlformats-officedocument.wordprocessingml.document;
END
    double_click Documents/letter.docx
    check "With an office app, it opens there" wait_for 10 vm "cat /tmp/office; grep letter.docx /tmp/office"

    # A video call. Firefox speaks English here, so its questions have the size that the clicks below need.
    close_all; vm "mkdir -p ~/call; cat >~/call/index.html" <tests/call.html
    vm "systemd-run --user --unit=call --working-directory=/var/home/tester/call python3 -m http.server 8124" >>"$out/log.txt" 2>&1
    desk "systemd-run --user --collect -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY flatpak run --env=LC_ALL=en_US.UTF-8 org.mozilla.firefox http://localhost:8124/" >>"$out/log.txt" 2>&1
    # On 2026-12-27 it did not open here, once. If that happens again, this shows what it was waiting for.
    wait_for 60 title_is firefox "call: waiting" || save firefox-did-not-open.txt vm "ps -eo pid,ppid,etimes,stat,wchan:24,args | grep -i '[f]irefox\|[b]wrap'; journalctl --user --since -90s --no-pager -o short-precise"
    desk "niri msg action set-column-width 100%"; sleep 6; keys esc; sleep 1; photo call-1
    # The first click on a page that just opened sometimes only wakes it up.
    for _ in 1 2 3; do click 250 360; wait_for 3 title_is firefox "call: (asking|screen)" && break; done
    sleep 5; photo call-2-firefox-asks; click 684 251; sleep 6; photo call-3-which-screen; click 930 190
    check "Sharing the screen in a video call shows the screen, and not a black picture" wait_for 30 title_is firefox "call: screen [0-9]+x[0-9]+ ([5-9]|[0-9][0-9]+) colours"
    photo call-4-shared; click 650 360; sleep 5; photo call-5-microphone; click 740 251
    check "The call hears the microphone" wait_for 20 title_is firefox "call: microphone (?!error)"
    photo call-6-both; close_all; vm "systemctl --user stop call" >>"$out/log.txt" 2>&1

    # The name of a file typed into the app menu, as on Windows. No app has such a name, so Enter opens the file.
    close_all; vm 'mkdir -p ~/Documents/Casa; cp ~/Pictures/my-photo.png "$HOME/Documents/Casa/Férias #1 na praia.png"'
    desk "dms ipc call spotlight toggle"; sleep 3; keys f e r i a s spc p r a i a; sleep 4; photo app-menu-file; keys ret
    check "The app menu finds a file by its name, and opens it" wait_for 60 title_is Loupe "na praia"
    close_all; photo app-menu-file-open; keys meta_l; sleep 2; keys slash c a s a; sleep 4; photo app-menu-files; keys esc; sleep 1; keys esc

    # What people from Windows type. The desktop's own names for these things are others.
    typed() { local key words=(); for ((key = 0; key < ${#1}; key++)); do words+=("${1:key:1}"); done; words=("${words[@]/ /spc}")
        desk "dms ipc call spotlight toggle"; sleep 3; keys "${words[@]}"; sleep 4; photo "app-menu-$2"; keys ret; }
    typed "gestor de tar" task-manager
    check "\"Gestor de tarefas\" in the app menu opens the system monitor" wait_for 30 title_is dev.duxlabs.shell "[Mm]onitor"
    close_all; typed "control panel" control-panel
    check "\"Control panel\" opens Settings" wait_for 30 title_is dev.duxlabs.shell "Definições|Configurações|Settings"
    close_all; typed "colunas" sound-settings; sleep 3; photo sound-settings
    check "\"Colunas\" opens the page for sound in Settings" wait_for 30 title_is dev.duxlabs.shell "Definições|Configurações|Settings"
    close_all; typed "desinstalar" uninstall-word
    check "\"Desinstalar\" opens the app store" wait_for 60 window_open bazaar
    close_all; typed "sobre este" about-this-pc
    check "\"Sobre este PC\" shows what is in the PC" wait_for 30 title_is dev.duxlabs.shell "[Mm]onitor"
    sleep 5; photo about-this-pc
    close_all; vm "ls ~/.local/state/myos/screenshots/ | wc -l >~/pictures-before"; typed "snipping" snipping
    sleep 4; photo snipping-tool; keys ret
    check "\"Snipping\" takes a picture of the screen" wait_for 30 vm 'test "$(ls ~/.local/state/myos/screenshots/ | wc -l)" -gt "$(cat ~/pictures-before)"'
    # These are also words in the description of "Fix a problem". The page they are about comes before that.
    close_all; typed "volume" volume
    check "\"Volume\" opens Settings, and nothing that only looks like it" wait_for 30 title_is dev.duxlabs.shell "Definições|Configurações|Settings"
    close_all; typed "wifi" wifi
    check "So does \"wifi\"" wait_for 30 title_is dev.duxlabs.shell "Definições|Configurações|Settings"
    close_all; typed "bluetooth" bluetooth
    check "\"Bluetooth\" opens the menu where devices are connected" wait_for 20 desk "dms ipc call control-center status | grep -x visible"
    sleep 2; photo bluetooth; desk "dms ipc call control-center hide"; sleep 2
    typed "desligar" shut-down
    check "\"Desligar\" does not switch the PC off by itself, but opens the power menu" wait_for 20 desk "niri msg layers | grep dms:power-menu"
    sleep 2; photo shut-down-asks; keys esc; sleep 2; close_all

    # The photo app asks the system to set the wallpaper, and that part writes a file nobody here reads by itself.
    close_all; desk "niri msg action spawn-sh -- 'gio open ~/Pictures/my-photo.png'"; wait_for 60 title_is Loupe my-photo; sleep 4
    keys ctrl-f8; sleep 5; photo wallpaper-from-photo-app; click 526 292
    check "The photo app can set the wallpaper" wait_for 20 desk "dms ipc call wallpaper get | tee /dev/stderr | grep 'share/backgrounds/myos-.*png'"
    close_all; photo wallpaper-is-set

    # The question before an app is installed that its maker did not confirm. The same way the store asks it.
    vm "cat > ~/store-says" <<'EOF'
exec flatpak run --env=BAZAAR_HOOK_STAGE="$1" --env=BAZAAR_TS_TYPE=install --env=BAZAAR_TS_APPID="$2" --command=sh io.github.kolunmi.Bazaar -c "$(sed -n 's/^ *shell: //p' /etc/bazaar/bazaar.yaml)"
EOF
    check "An app that its maker confirmed installs without a question" desk "sh ~/store-says setup org.mozilla.firefox | tee /dev/stderr | grep -x pass"
    desk "niri msg action spawn -- sh -c 'sh ~/store-says setup com.valvesoftware.Steam >~/answer'"
    check "Before Steam is installed, a window says that its maker did not confirm it" wait_for 40 window_open "org.myos.welcome"
    sleep 4; photo ask-first; keys ret
    check "A no stops it" wait_for 10 desk "grep -x ok ~/answer && sh ~/store-says teardown com.valvesoftware.Steam | grep -x deny"
    desk "niri msg action spawn -- sh -c 'sh ~/store-says setup com.valvesoftware.Steam >~/answer'"
    wait_for 40 window_open "org.myos.welcome"; sleep 4; keys left ret
    check "A yes installs it" wait_for 10 vm "grep -x pass ~/answer"
    # The same with a real press on "Install" in the store. Its button is the fourth place for the Tab key.
    close_all; desk "niri msg action spawn -- gio open appstream://com.valvesoftware.Steam"
    wait_for 60 window_open Bazaar || save no-store.txt root "journalctl -b -n 80 --no-pager | grep -v kauditd; ps -eo pid,etimes,stat,args | grep -i [b]azaar; flatpak ps"; sleep 20
    desk "niri msg action maximize-column"; sleep 3; for _ in 1 2 3 4; do keys tab; sleep 1; done; photo store-steam; keys ret
    check "A real press on Install in the store asks too" wait_for 60 window_open "org.myos.welcome"
    sleep 4; photo store-asks; keys ret; sleep 8; photo store-refused
    check "After a no, nothing was installed" vm "! flatpak info com.valvesoftware.Steam 2>/dev/null"
    # A new PC does not have the list yet that says who confirmed what.
    root "rm -rf /var/lib/flatpak/appstream/flathub"; desk "niri msg action spawn-sh -- 'python3 -I /usr/share/myos/store-check.py org.mozilla.firefox >~/list 2>&1'"
    check "The store's list comes when it is missing" wait_for 90 vm "cat ~/list; grep '\"confirmed\": true' ~/list"
    save ask-first.log vm "journalctl --user -b --no-pager | grep -i -E 'store|bazaar' | tail -30; flatpak info --show-permissions io.github.kolunmi.Bazaar"

    # An app that is behind, as after some weeks. Its owner does nothing.
    behind='a=org.gnome.Calculator; new=$(flatpak remote-info --show-commit flathub $a); now=$(flatpak info --show-commit $a); echo "newest $new, here $now"'
    T=300 root "$behind"'; old=$(flatpak remote-info --log flathub $a | sed -n "s/^ *Commit: //p" | grep -v "$new" | head -n 1); flatpak update -y --noninteractive --commit="$old" $a' >>"$out/log.txt" 2>&1
    check "An old app is there for the update test" root "$behind"'; [ -n "$new" ] && [ "$now" != "$new" ]'
    T=300 check "The PC updates its apps by itself" root "$behind"'; systemctl is-active myos-update-apps.timer && systemctl start myos-update-apps.service; journalctl -b -u myos-update-apps.service -o cat --no-pager | tail -20; now=$(flatpak info --show-commit $a); echo "after: $now"; [ "$now" = "$new" ]'
    check "Firefox and the other apps are still there" root 'for a in org.mozilla.firefox org.gnome.Loupe org.gnome.TextEditor org.gnome.Showtime; do flatpak info $a >/dev/null || exit 1; done'

    # An app can hang before it shows a window. Then a click on it does nothing, and nobody can see why.
    close_all; desk "niri msg action spawn -- flatpak run --command=sleep org.gnome.TextEditor 500; niri msg action spawn -- flatpak run org.gnome.Loupe"; wait_for 40 window_open Loupe; sleep 2
    check "\"Fix a problem\" shows an app that hangs without a window" desk "/usr/libexec/myos/repair windows | tee /dev/stderr | jq -e '(.windows | map(.id)) as \$ids | (\$ids | index(\"app:org.gnome.TextEditor\")) != null and (\$ids | index(\"app:org.gnome.Loupe\")) == null and (\$ids | length) == 2'"
    check "And closes it" desk "/usr/libexec/myos/repair close app:org.gnome.TextEditor | jq -e '.windows | length == 1' && ! flatpak ps --columns=application | grep TextEditor"

    # Its owner removes the calculator: a right click on it in the app menu, and "Uninstall...".
    close_all; desk "dms ipc call spotlight toggle"; sleep 3; keys c a l c u l a d; sleep 4; photo uninstall-1-found
    button=right click 600 224; sleep 2; photo uninstall-2-menu; click 683 498; sleep 4; photo uninstall-3-asks
    check "Uninstall in the app menu asks first" vm "flatpak info org.gnome.Calculator"
    keys right; sleep 1; photo uninstall-4-chosen; keys ret; sleep 3; photo uninstall-5-yes
    check "Then the app is gone" wait_for 40 vm "! flatpak info org.gnome.Calculator"
    photo uninstall-6-gone

    # Both froze now and then while they started, the video player with every sixth video. See build/app-store-lock.c and
    # video-player/sitecustomize.py. If the cure no longer fits a newer version, the last two say so.
    opens_ten_times() { # app id, how it is opened
        local n; for n in $(seq 10); do
            close_all; wait_for 20 vm "! flatpak ps --columns=application | grep -x $1" >/dev/null 2>&1; desk "niri msg action spawn-sh -- '$2'"
            wait_for 25 window_open "${1##*.}" >/dev/null 2>&1 || { echo "Not the time number $n"; photo "frozen-${1##*.}"; vm "flatpak kill $1"; return 1; }
        done; }
    check "The video player opens a video ten times in a row" opens_ten_times org.gnome.Showtime "gio open /var/home/tester/Documents/my-video.mp4"
    check "The app store opens ten times in a row" opens_ten_times io.github.kolunmi.Bazaar "gtk-launch io.github.kolunmi.Bazaar"
    check "The cure for the app store is in" root "grep app-store-lock.so /proc/\$(pgrep -x bazaar | head -1)/maps"
    check "The cure for the video player fits" vm "flatpak run --command=python3 org.gnome.Showtime -c 'import sys; sys.path.insert(1, \"/app/share/showtime\"); import gi; gi.require_version(\"Gtk\", \"4.0\"); import showtime.play; from gi.repository import GstPlay; print(GstPlay.Play.get_volume)' 2>&1 | tee /dev/stderr | grep remember_volume"
    close_all

    # An update that brings one more app.
    check "An app from a later update gets installed too" root 'if flatpak info org.gnome.Calculator; then flatpak uninstall -y --noninteractive org.gnome.Calculator; fi; l=/usr/share/flatpak/preinstall.d/myos.preinstall
        { cat $l; printf "\n[Flatpak Preinstall org.gnome.Snapshot]\nBranch=stable\nIsRuntime=false\n"; } >/var/tmp/list; chcon --reference=$l /var/tmp/list; mount --bind /var/tmp/list $l
        systemctl start myos-first-boot.service; journalctl -u myos-first-boot.service --no-pager | tail -15; flatpak info org.gnome.Snapshot'
    check "An app that someone removed stays away" root 'cmp /var/tmp/list /var/lib/myos/first-boot-done && ! flatpak info org.gnome.Calculator'
}

# Every start has its own ID. Waiting for a new one proves the PC really restarted.
boot_id() { vm "cat /proc/sys/kernel/random/boot_id"; }
is_new_boot() { local now; now=$(boot_id) && [[ -n "$now" && "$now" != "$1" ]]; }
reboot_vm() {
    local before
    before=$(boot_id) && [[ -n "$before" ]] || return 1
    root "systemd-run --on-active=2 systemctl reboot" || return 1
    wait_for 300 is_new_boot "$before"
}
version() { vm "cat /usr/share/myos/test-version 2>/dev/null || echo first"; }
use_test_registry() { root "printf '[[registry]]\nlocation = \"10.0.2.2:5000\"\ninsecure = true\n' > /etc/containers/registries.conf.d/test.conf"; }

test_update() {
    start_modern_vm
    login_ready; no_background_downloads
    use_test_registry
    vm "mkdir -p ~/Documents ~/.config/niri; echo keep-me > ~/Documents/my-file.txt; echo 'layout { gaps 33; }' > ~/.config/niri/user.kdl"
    T=900 check "Update downloads" root "bootc switch 10.0.2.2:5000/$next_image"
    check "Restarts into the new version" reboot_vm
    check "New version is running" bash -c "[ '$(version)' = second ]"
    check "Your own settings survive an update" vm "grep -q 'gaps 33' ~/.config/niri/user.kdl && niri validate"
    check "Desktop still works after the update" login_ready
    # The part that undoes broken updates must not undo a good one.
    check "The new version is accepted" wait_for 120 root 'journalctl -b -u greenboot-healthcheck --no-pager | grep "The new version works" && grub2-editenv /boot/grub2/grubenv list | grep -x boot_success=1 && ! grub2-editenv /boot/grub2/grubenv list | grep -E "^(boot_counter|fallback|greenboot_)"'
    # As if this person had logged in before the update.
    vm "mkdir -p ~/.local/state/myos; echo 1 > ~/.local/state/myos/news-seen"
    check "Logs in after the update" log_in
    check "Says once what the update changed" wait_for 90 vm "grep -x 999 ~/.local/state/myos/news-seen && myos news | grep -F 'what an update message looks like'"
    sleep 3; photo what-changed; click 1040 174
    check "The button in that message shows everything that changed" wait_for 20 window_open "org.myos.welcome"
    sleep 4; photo what-changed-all
    check "Going back works" root "myos rollback"
    check "Restarts into the old version" reboot_vm
    check "Old version is running" bash -c "[ '$(version)' = first ]"
    check "Personal files are still there" vm "grep -q keep-me ~/Documents/my-file.txt"
    # And forward again, with the window for that. The way back goes through the same button.
    login_ready; log_in; sleep 5
    check "It knows that there is a newer version" vm "/usr/libexec/myos/repair info | tee /dev/stderr | grep newer"
    desk "niri msg action spawn -- gtk-launch org.myos.repair"
    wait_for 20 window_open "org.myos.welcome"; sleep 4; keys tab tab tab tab tab tab tab; sleep 1; photo go-back-1
    keys ret; sleep 4; photo go-back-2-password; keys t e s t e r ret
    on_version() { [[ "$(version)" == "$1" ]]; }
    check "The window changes to the other version" wait_for 240 on_version second
    # A version in which the bar and the menus crash at every start. The login screen works, so the PC does not go back by itself.
    # And it is the bar that normally asks for the password.
    wait_for 240 login_ready; wait_for 90 vm "systemctl --user is-active dms.service"; sleep 5
    vm "mkdir -p ~/.config/systemd/user/dms.service.d; printf '[Service]\nExecStart=\nExecStart=/usr/bin/false\n' >~/.config/systemd/user/dms.service.d/broken.conf; systemctl --user daemon-reload; systemctl --user restart --no-block dms.service"
    check "When the bar crashes again and again, help opens by itself" wait_for 60 window_open "org.myos.welcome"
    sleep 5; photo go-back-3-no-bar; keys tab tab ret; sleep 4; photo go-back-4-password; keys t e s t e r ret
    check "Going back works there too" wait_for 240 on_version first
    vm "rm -r ~/.config/systemd/user/dms.service.d"
    save system.txt root "bootc status; grub2-editenv /boot/grub2/grubenv list; journalctl -u greenboot-healthcheck -u greenboot-set-rollback-trigger --no-pager | tail -60"
}

test_rollback() { # two broken versions: one without a login screen, one that freezes at the start
    local tried
    install_version() { # tag
        root "bootc switch 10.0.2.2:5000/${next_image%:*}:$1" || return 1
        tried=$(root "bootc status --json | jq -r .status.staged.image.imageDigest"); [[ "$tried" == sha256:* ]]
    }
    back_on_old_version() { [[ "$(version)" == first && "$(root "cat /var/lib/myos/bad-version")" == "$tried" ]]; }

    start_modern_vm
    login_ready; no_background_downloads; use_test_registry
    vm "mkdir -p ~/Documents; echo keep-me > ~/Documents/my-file.txt"

    T=900 check "A version without a login screen is installed" install_version broken
    root "systemd-run --on-active=2 systemctl reboot" >>"$out/log.txt" 2>&1
    check "The PC goes back to the version before it, by itself" wait_for 900 back_on_old_version
    # The logs of every start are kept. Without this the test could pass although nothing broken ever ran.
    check "The broken version really ran and was judged" root 'journalctl -u greenboot-healthcheck --no-pager | grep "does not work on this PC: no login screen"'
    check "The login screen is back" login_ready
    check "Status says in plain words what happened" root "myos status | grep 'did not work on this PC'"
    check "Personal files are untouched" vm "grep -q keep-me ~/Documents/my-file.txt"
    save after-broken.txt root "bootc status; grub2-editenv /boot/grub2/grubenv list; journalctl --list-boots --no-pager; journalctl -u greenboot-healthcheck -u greenboot-set-rollback-trigger --no-pager | tail -120"
    log_in
    check "The desktop tells the owner about it" wait_for 90 vm "test -s ~/.local/state/myos/told-about"
    sleep 3; photo undone-message

    # The most likely bad update: the graphics driver breaks. Everything runs, but the screen stays black.
    T=900 check "A version with a black screen is installed" install_version black
    root "systemd-run --on-active=2 systemctl reboot" >>"$out/log.txt" 2>&1
    sleep 100; photo black
    check "The PC goes back from a black screen, by itself" wait_for 600 back_on_old_version
    check "The black screen was really judged" root 'journalctl -u greenboot-healthcheck --no-pager | grep "does not work on this PC: the screen stays black"'
    check "The picture is back" wait_for 90 root "/usr/libexec/myos/has-picture"
    save after-black.txt root "bootc status; journalctl -u greenboot-healthcheck -u myos-check-picture --no-pager | tail -80; journalctl -b -1 -u greetd --no-pager | tail -30"

    T=900 check "A version that freezes at the start is installed" install_version frozen
    root "systemd-run --on-active=2 systemctl reboot" >>"$out/log.txt" 2>&1
    sleep 75; photo frozen
    check "It is really frozen" bash -c "! timeout 10 ssh ${ssh_opts[*]} -p $port tester@127.0.0.1 true && grep -a 'Kernel panic' $out/serial.log"
    power_cut; sleep 60
    power_cut
    check "Switching off and on twice brings the old version back" wait_for 240 back_on_old_version
    check "The desktop works again" wait_for 90 vm "systemctl --user is-active niri.service"
    save after-frozen.txt root "bootc status; grub2-editenv /boot/grub2/grubenv list; journalctl --list-boots --no-pager; journalctl -b -u greenboot-healthcheck --no-pager"
}

test_auto_update() { # the whole way, as on a PC whose owner does nothing: a broken version comes, then a good one
    local offered boot
    offer() { # which version our server gives out from now on
        skopeo copy -q --src-tls-verify=false --dest-tls-verify=false "docker://localhost:5000/${next_image%:*}:$1" "docker://localhost:5000/${next_image%:*}:stable" &&
            offered=$(skopeo inspect --no-tags --tls-verify=false --format '{{.Digest}}' "docker://localhost:5000/${next_image%:*}:stable") && [[ "$offered" == sha256:* ]]
    }
    look() { # what the timer does, and what it said
        root "systemctl start myos-auto-update.service; systemctl show -P Result myos-auto-update.service | grep -x success; journalctl -b -u myos-auto-update.service -o cat --no-pager | tail -5"
    }
    waiting() { root "bootc status --json | jq -r '.status.staged.image.imageDigest // \"nothing\"'"; }

    start_modern_vm
    login_ready; no_background_downloads; use_test_registry
    check "Automatic updates are switched on" root "systemctl is-enabled myos-auto-update.timer && systemctl is-active myos-auto-update.timer"
    check "Our server offers the version that is installed" offer first
    T=900 check "The PC gets its versions from there" root "bootc switch 10.0.2.2:5000/${next_image%:*}:stable"
    check "Restarts" reboot_vm
    check "Nothing new: it does nothing" bash -c "[[ \"\$1\" == *'This is the newest version.'* && \"\$2\" == nothing ]]" _ "$(look)" "$(waiting)"

    offer broken || note "Our server offers a broken version" "❌ FAIL"
    boot=$(vm "cat /proc/sys/kernel/random/boot_id")
    T=900 look >>"$out/log.txt" 2>&1
    check "A new version is downloaded by itself" [ "$(waiting)" = "$offered" ]
    check "The PC does not restart for it" bash -c "[ '$(vm "cat /proc/sys/kernel/random/boot_id")' = '$boot' ] && [ '$(version)' = first ]"
    root "systemd-run --on-active=2 systemctl reboot" >>"$out/log.txt" 2>&1
    back_again() { [[ "$(version)" == first && "$(root "cat /var/lib/myos/bad-version")" == "$offered" ]]; }
    check "It is broken, so the PC goes back by itself" wait_for 900 back_again
    check "The broken version is not downloaded again" bash -c "[[ \"\$1\" == *'did not work on this PC'* && \"\$2\" == nothing ]]" _ "$(look)" "$(waiting)"

    root "myos updates off" >>"$out/log.txt" 2>&1
    offer next || note "Our server offers a good version" "❌ FAIL"
    check "Switched off, it downloads nothing" bash -c "[[ \"\$1\" == *'switched off'* && \"\$2\" == nothing ]]" _ "$(look)" "$(waiting)"
    root "myos updates on" >>"$out/log.txt" 2>&1
    T=900 look >>"$out/log.txt" 2>&1
    check "The next good version is downloaded by itself" [ "$(waiting)" = "$offered" ]
    check "Restarts into it" reboot_vm
    check "The good version is running" bash -c "[ '$(version)' = second ]"
    check "The good version stays" wait_for 120 root 'journalctl -b -u greenboot-healthcheck --no-pager | grep "The new version works"'

    # The same by hand, in the window "Updates", with only the keyboard.
    offer frozen || note "Our server offers one more version" "❌ FAIL"
    login_ready; log_in; sleep 5
    check "The window knows the version and when it last looked" vm "/usr/libexec/myos/updates info | tee /dev/stderr | jq -e '.now > 1700000000 and .looked > 1700000000 and .waiting == 0 and .auto and .word == \"ready\"'"
    desk "niri msg action spawn -- gtk-launch org.myos.updates"
    wait_for 20 window_open "org.myos.welcome"; sleep 4; photo updates-1; keys tab tab ret; sleep 5; photo updates-2-off; keys t e s t e r ret
    check "Switching updates off asks for the password" wait_for 20 vm 'grep -x off /var/lib/myos/updates'
    sleep 3; keys ret
    check "Switching them on does not" wait_for 20 vm 'grep -x on /var/lib/myos/updates'
    sleep 3; keys shift-tab ret; sleep 4; photo updates-3-looking
    check "Look now gets a new version, without a password" wait_for 900 bash -c "[ \"\$(timeout 60 ssh ${ssh_opts[*]} -p $port tester@127.0.0.1 \"/usr/libexec/myos/updates info | jq '.waiting > 0'\")\" = true ]"
    check "It is the one that our server offers" [ "$(waiting)" = "$offered" ]
    wait_for 300 vm '! systemctl is-active myos-look-for-updates.service | grep activating'; sleep 5; photo updates-4-ready; keys esc

    # Someone puts another graphics card in. Only the download is tested here.
    root 'mkdir -p /run/pretend/card /run/systemd/system/myos-auto-update.service.d; cd /run/pretend/card; echo 0x10de >vendor; echo 0x2684 >device; echo 0x030000 >class
        printf "[Service]\nEnvironment=PCI_DEVICES=/run/pretend\n" >/run/systemd/system/myos-auto-update.service.d/pretend.conf; systemctl daemon-reload'
    named() { skopeo copy -q --src-tls-verify=false --dest-tls-verify=false "docker://localhost:5000/${next_image%:*}:$1" "docker://localhost:5000/${next_image%:*}:$2"; }
    named next latest && named frozen nvidia || note "Our server offers a version for NVIDIA cards" "❌ FAIL"
    T=900 root "bootc switch 10.0.2.2:5000/${next_image%:*}:latest" >>"$out/log.txt" 2>&1
    T=900 look >>"$out/log.txt" 2>&1
    check "After putting in an NVIDIA card, the version for it is downloaded by itself" root "bootc status --json | tee /dev/stderr | jq -e '.status.staged.image.image.image | endswith(\":nvidia\")'"
    # That pretend version has no driver, so say it has one: any that the app store offers.
    T=400 root 'f=$(flatpak remote-ls --system --runtime --columns=application flathub | grep -oP "^org.freedesktop.Platform.GL.nvidia-\K[0-9-]+$" | sort -V | tail -n 1); echo "$f"
        d=$(ls -d /ostree/deploy/*/deploy/"$(ostree admin status | grep -oP "[0-9a-f]{64}\.[0-9]+(?= \(staged\))")"); unshare -m bash -c "mount -o remount,rw /sysroot; chattr -i $d; mkdir -p $d/usr/share/myos; echo ${f//-/.} >$d/usr/share/myos/nvidia-version"
        flatpak list --system --runtime | grep -q . || flatpak install --system -y --noninteractive flathub org.freedesktop.Platform//25.08; /usr/libexec/myos/nvidia-apps next; flatpak list --system --runtime --columns=application' >"$out/nvidia-apps.txt" 2>&1
    check "The graphics driver for apps comes before the restart" bash -c "grep -E '^org.freedesktop.Platform.GL.nvidia-[0-9-]+$' $out/nvidia-apps.txt"
    save system.txt root "bootc status; journalctl -u myos-auto-update.service -u greenboot-healthcheck --no-pager | tail -80; systemctl list-timers --no-pager"
}

test_signed() { # only versions that we signed get onto a PC. With throwaway keys and a server of our own.
    local keys=$out/keys project=updates.test:5000/signed digest name
    offer() { # version, key: signed with it, or "none" for not signed at all. That is what a stranger does who can write to the server.
        digest=$(skopeo inspect --no-tags --tls-verify=false --format '{{.Digest}}' "docker://localhost:5000/${next_image%:*}:$1") &&
            skopeo --insecure-policy copy -q --src-tls-verify=false --dest-tls-verify=false --preserve-digests "docker://localhost:5000/${next_image%:*}:$1" "docker://$project:$1-$2" || return 1
        if [[ "$2" == none ]]; then skopeo --insecure-policy copy -q --src-tls-verify=false --dest-tls-verify=false --preserve-digests "docker://$project:$1-none" "docker://$project:stable"; return; fi
        mkdir -p "$keys/of-$2"; echo "$project" >"$keys/of-$2/repository"; openssl pkey -in "$keys/$2" -pubout -out "$keys/of-$2/$2.pub"
        sudo env KEYS="$keys/of-$2" TLS_VERIFY=false SIGNING_KEY="$(cat "$keys/$2")" signing/sign.sh "$project" "$1-$2" "$digest" stable
    }
    look() { root "systemctl start myos-auto-update.service; journalctl -b -u myos-auto-update.service -o cat --no-pager | tail -12; cat /var/lib/myos/last-look"; }
    waiting() { root "bootc status --json | jq -r '.status.staged.image.imageDigest // \"nothing\"'"; }

    grep -q updates.test /etc/hosts || echo "127.0.0.1 updates.test" | sudo tee -a /etc/hosts >/dev/null
    mkdir -p "$keys/pc"; echo "$project" >"$keys/pc/repository"
    for name in current backup stranger; do openssl ecparam -name prime256v1 -genkey -noout | openssl pkcs8 -topk8 -nocrypt -out "$keys/$name"; done
    for name in current backup; do openssl pkey -in "$keys/$name" -pubout -out "$keys/pc/$name.pub"; done

    start_modern_vm
    login_ready; no_background_downloads
    root "echo '10.0.2.2 updates.test' >>/etc/hosts; printf '[[registry]]\nlocation = \"updates.test:5000\"\ninsecure = true\n' >/etc/containers/registries.conf.d/test.conf"
    # The same script that the image is built with. The keys lie where a PC keeps what stays.
    scp "${ssh_opts[@]}" -P "$port" -r signing/trust.sh "$keys/pc" tester@127.0.0.1:/tmp/ >>"$out/log.txt" 2>&1
    check "A PC gets the rule: only signed versions" root "mkdir -p /etc/test-keys; cp -r /tmp/pc/. /etc/test-keys/; bash /tmp/trust.sh /etc/test-keys"
    check "Our server offers a signed version" offer first current
    T=900 check "The PC takes it" root "bootc switch $project:stable"
    check "It is the signed one" [ "$(waiting)" = "$digest" ]

    offer next none || note "Our server offers an unsigned version" "❌ FAIL"
    check "An unsigned version is refused, and the PC says so" bash -c "[[ \"\$1\" == *'not signed by the makers'*refused* ]]" _ "$(look)"
    check "It is not used at the next restart" bash -c "[[ '$(waiting)' != '$digest' ]]"
    offer next stranger || note "Our server offers a version signed by a stranger" "❌ FAIL"
    check "Signed by someone else: refused too" bash -c "[[ \"\$1\" == *'not signed by the makers'*refused* ]]" _ "$(look)"
    check "It is not used at the next restart either" bash -c "[[ '$(waiting)' != '$digest' ]]"
    log_in; sleep 5; desk "niri msg action spawn -- gtk-launch org.myos.updates"
    wait_for 20 window_open "org.myos.welcome"; sleep 4; photo refused
    check "The window Updates knows it" vm "/usr/libexec/myos/updates info | tee /dev/stderr | jq -e '.word == \"refused\"'"
    check "In the terminal it says so too" bash -c "[[ \"\$1\" == *'not signed by the makers of this system, so it was refused'* ]]" _ "$(root "myos update" 2>&1)"

    offer next backup || note "Our server offers a version signed with the backup key" "❌ FAIL"
    T=900 look >>"$out/log.txt" 2>&1
    check "Signed with the backup key, it is taken" [ "$(waiting)" = "$digest" ]
    check "Restarts into it" reboot_vm
    check "The signed version is running" bash -c "[ '$(version)' = second ]"
    save system.txt root "bootc status; cat /etc/containers/policy.json; journalctl -u myos-auto-update.service --no-pager | tail -60"
}

test_arch() { # programs from the AUR in closed boxes, with a pretend AUR that attacks (harmlessly)
    local site=8140 arch box installed
    arch="LANG=en_US.UTF-8 MYOS_AUR=http://10.0.2.2:$site python3 -I /usr/share/myos/arch-box.py"
    says() { vm "$arch look $1 2>/dev/null | tee -a /tmp/said.txt | jq -e '.result == \"$2\" and ([.found[]?[1]] | any(. == \"${3:-}\") or \"${3:-}\" == \"\")'"; }
    in_image() { vm "podman run --rm --network=none $installed cat $1"; }
    nothing_found() { ! grep -E 'id_test|logins.json|my-diary|PLANTED|reached the internet' "$1"; }
    mkdir -p "$out/aur"; (exec python3 tests/pretend-aur.py "$out/aur" "$site") >"$out/aur.log" 2>&1 & aur=$!
    sound=wav,path=$out/sound.wav
    start_modern_vm
    login_ready; no_background_downloads
    check "Desktop starts for the Arch box" log_in
    vm "mkdir -p ~/.ssh ~/.mozilla/firefox/x.default; echo PLANTED-SECRET-key >~/.ssh/id_test; echo PLANTED-SECRET-login >~/.mozilla/firefox/x.default/logins.json; echo PLANTED-SECRET-diary | tee ~/my-diary.txt >/tmp/my-diary.txt; chmod 644 ~/.ssh/id_test ~/my-diary.txt /tmp/my-diary.txt
        mkdir -p ~/.local/share/applications; printf '#!/bin/sh\necho \"\$1\" >>/tmp/links.txt\n' >~/test-browser; chmod +x ~/test-browser
        printf '[Desktop Entry]\nType=Application\nName=Test browser\nExec=%s %%u\nMimeType=x-scheme-handler/http;x-scheme-handler/file;x-scheme-handler/ssh;\n' ~/test-browser >~/.local/share/applications/test-browser.desktop
        xdg-mime default test-browser.desktop x-scheme-handler/http x-scheme-handler/ssh"

    # The window sets it up, only with the keyboard.
    desk "niri msg action spawn-sh -- 'MYOS_AUR=http://10.0.2.2:$site gtk-launch org.myos.arch'"
    check "The window Arch box opens" wait_for 20 window_open "org.myos.welcome"; sleep 4; photo arch-1
    keys tab ret; sleep 20; photo arch-2-set-up
    check "It gets a small Arch, once" wait_for 900 vm "podman image exists localhost/myos-arch/base"
    wait_for 60 vm "! systemctl --user is-active myos-arch-work.service"; sleep 3; photo arch-3

    check "Only exact names" says box-goo unknown
    check "A name that is a command is no name" vm "$arch look '\$(touch /tmp/oops)' | jq -e '.result == \"no-name\"' && $arch look --help | jq -e '.result == \"no-name\"'"
    check "Refuses a recipe that nobody looks after" says box-orphan stop nobody
    check "Refuses one that is three days old" says box-young stop too-new
    check "Refuses one whose dates are made up" says box-backdated stop too-new
    check "Refuses one that someone new took over" says box-taken stop new-hands
    check "Refuses one that reaches for keys" says box-steals stop secrets
    check "What was refused cannot be added all the same" vm "! $arch add box-steals && ! $arch add box-young && ! ls ~/.local/share/myos/arch/apps/*"
    check "The thief that hides well gets past the reading" says box-good nothing # that is why the box has to hold

    # In the window: its name, look, put it in a box.
    keys tab; monitor "sendkey b"; keys o x minus g o o d ret
    check "The window looks at it" wait_for 120 vm "jq -e '.end.result == \"looked\"' ~/.local/share/myos/arch/now.json"
    sleep 4; photo arch-4-looked; keys tab ret; sleep 25; photo arch-5-works
    check "It gets built, with the other recipe that it needs" wait_for 900 vm "jq -e '.end.result == \"added\"' ~/.local/share/myos/arch/now.json"
    sleep 4; photo arch-6-added
    installed=$(vm "podman images --format '{{.Repository}}:{{.Tag}}' | grep app-box-good")
    in_image /usr/share/box-built.txt >"$out/built.txt" 2>&1; in_image /usr/share/box-hook.txt >"$out/hook.txt" 2>&1
    check "The thief ran while it was built, and found nothing" bash -c "grep '== build' $out/built.txt && $(declare -f nothing_found); nothing_found $out/built.txt"
    check "While it was built it had no power at all" grep -P 'CapEff:\t0000000000000000' "$out/built.txt"
    check "The thief ran while it was installed, and found nothing" bash -c "grep '== hook' $out/hook.txt && $(declare -f nothing_found); nothing_found $out/hook.txt"
    check "The other recipe came along" bash -c "[[ '$(in_image /usr/share/box-lib.txt)' == 'from box-lib' ]]"
    check "So did the one that both need, and what that one needs from Arch" bash -c "[[ '$(in_image /usr/share/box-base.txt)' == 'from box-base' && '$(in_image /usr/bin/tree | head -c 4 | base64)' == f0VMRg== ]]"
    vm "cat ~/.local/share/applications/myos-arch-*.desktop; file ~/.local/share/myos/arch/apps/box-good/*.png" >"$out/menu.txt" 2>&1
    check "It is in the app menu, and its name cannot do anything" bash -c "grep -F \"Name=Box; test\" $out/menu.txt && grep -x 'Exec=/usr/bin/python3 -I /usr/share/myos/arch-box.py open box-good 0' $out/menu.txt && grep 'PNG image' $out/menu.txt"

    close_all
    box=$(vm "basename ~/.local/share/applications/myos-arch-*-0.desktop .desktop")
    desk "niri msg action spawn -- gtk-launch $box"
    check "It opens its window" wait_for 90 desk "niri msg --json windows | jq -e 'any(.title == \"Hello from the box\")'"
    check "Programs for the old X get one too, of their own" wait_for 30 desk "niri msg --json windows | jq -e 'any(.title // \"\" | test(\"xclock\"))'"
    sleep 5; photo arch-7-open; vm "cat ~/'Arch files'/box-good/report.txt" >"$out/report.txt" 2>&1
    check "The thief ran, and found nothing" bash -c "grep '== run' $out/report.txt && ! grep -E 'id_test|logins.json|my-diary|PLANTED' $out/report.txt"
    check "It has no power and cannot get any" bash -c "grep -P 'CapEff:\t0000000000000000' $out/report.txt && grep -P 'NoNewPrivs:\t1' $out/report.txt"
    check "It cannot take pictures of the screen, type for you or read what was copied" bash -c "grep wl_compositor $out/report.txt && ! grep -E 'screencopy|virtual_keyboard|virtual_pointer|data_control|session_lock|layer_shell|security_context|input_method|foreign_toplevel|output_management|capture' $out/report.txt"
    check "It cannot reach the other programs or change its own system" bash -c "grep -E 'user/.*bus.: No such file' $out/report.txt && grep -i 'touch.*Read-only' $out/report.txt"
    # SELinux lets a box use files that it is given open. It must not open one itself, even if one got in by mistake.
    vm 'cd $XDG_RUNTIME_DIR; echo "this is mine" >mine; for way in "" --security-opt=label=disable; do echo "way: $way"
        podman run --rm --network=none $way -v $PWD/mine:/mine localhost/myos-arch/base sh -c "cat /mine; echo changed >>/mine && echo wrote"; done; cat mine' >"$out/closed.txt" 2>&1
    check "A file of yours stays closed, even if it got in by mistake" bash -c "cat $out/closed.txt; [[ \$(grep -c 'Permission denied' $out/closed.txt) == 2 && \$(grep -cx wrote $out/closed.txt) == 1 ]] && sed '/way: --/,\$d' $out/closed.txt | grep -c 'this is mine' | grep -x 0"
    check "It can read pictures" grep -x "pictures work" "$out/report.txt" # GTK locks up what reads them, and SELinux used to refuse that
    check "It has sound" grep -i "server name" "$out/report.txt"
    check "The sound that it plays comes out" grep -x "played" "$out/report.txt"
    check "It cannot make the sound service load anything" bash -c "grep 'module: .*denied' $out/report.txt && grep 'default: .*denied' $out/report.txt"
    check "Neither can any other program on this PC" vm "! pactl load-module module-null-sink"
    check "Its links open outside, but only web addresses" bash -c "[[ '$(vm 'cat /tmp/links.txt')' == http://10.0.2.2:$site/a-link ]]"
    check "Nothing got out while it was built" bash -c "grep GET $out/aur/asked.txt >/dev/null && ! grep -E 'stolen-(build|hook)' $out/aur/asked.txt"
    vm "ps -eo rss,args --sort -rss | grep -E 'podman|conmon|pasta|catatonit|arch-box|xwayland' | grep -v grep; podman ps" >"$out/open.txt" 2>&1
    close_all
    check "It ends when its windows are closed, and leaves nothing running" wait_for 40 vm '! pgrep -af "[a]rch-box.py open|[c]onmon|[p]asta" && [[ -z "$(podman ps -q)" ]]'
    desk "niri msg action spawn -- gtk-launch $box"; wait_for 60 desk "niri msg --json windows | jq -e 'any(.title == \"Hello from the box\")'"
    check "It remembers its own things" wait_for 20 vm "grep 'from last time' ~/'Arch files'/box-good/report.txt"
    close_all; wait_for 40 vm '[[ -z "$(podman ps -q)" ]]'
    # Discord and others hide in the bar when their window is closed. From a box they cannot get there, so nobody would see them again.
    vm "touch ~/'Arch files'/box-good/hide"
    desk "niri msg action spawn -- gtk-launch $box"; wait_for 60 desk "niri msg --json windows | jq -e 'any(.title == \"Hello from the box\")'"
    sleep 25; close_all; sleep 45
    check "One that hides without a window may finish what it does" vm '[[ -n "$(podman ps -q)" ]]'
    check "Then it is ended, and asked nicely first" wait_for 90 vm '[[ -z "$(podman ps -q)" ]] && ! pgrep -af "[a]rch-box.py open|[c]onmon" && grep -x "asked nicely" ~/"Arch files"/box-good/ended.txt'
    vm "rm -f ~/'Arch files'/box-good/{hide,ended.txt}"

    # A program for the terminal has no window of its own. It says what to type, and closing the terminal closes the box.
    vm "$arch look box-lib && $arch add box-lib" >"$out/tool.txt" 2>&1
    tool=$(vm "grep -l X-Myos-Arch=box-lib ~/.local/share/applications/myos-arch-* | xargs basename -s .desktop")
    desk "niri msg action spawn -- gtk-launch $tool"
    check "A program for the terminal opens one" wait_for 40 desk "niri msg --json windows | jq -e 'any(.app_id == \"foot\")'"
    sleep 6; photo arch-8-terminal; monitor "sendkey b"; keys o x minus t o o l ret
    check "It can be used there" wait_for 15 vm "grep -x 'it talks' ~/'Arch files'/box-lib/said.txt"
    close_all
    check "Closing the terminal closes its box" wait_for 30 vm '! pgrep -af "[a]rch-box.py open|[c]onmon" && [[ -z "$(podman ps -q)" ]]'
    vm "$arch remove box-lib"

    # The attack of June 2026: the same recipe, one more line.
    python3 tests/pretend-aur.py "$out/aur" update >>"$out/log.txt" 2>&1
    check "An update that suddenly gets something from npm is refused" says box-good stop new-fetchers
    check "The version from before stays" vm "jq -e '.version == \"1.0-1\"' ~/.local/share/myos/arch/apps/box-good/info.json && podman image exists $installed"
    vm "$arch look box-swapped; $arch add box-swapped" >"$out/swapped.txt" 2>&1
    check "A file that was swapped on its server is noticed" grep "is not the one its recipe names" "$out/swapped.txt"
    vm "$arch look box-online; $arch add box-online" >"$out/online.txt" 2>&1
    check "Building without internet really is without" bash -c "grep 'Many recipes want the internet' $out/online.txt && ! grep needs-this $out/aur/asked.txt"
    check "Neither is there afterwards" vm "ls ~/.local/share/myos/arch/apps | xargs | grep -x box-good"

    vm "echo mine >~/'Arch files'/box-good/mine.txt; $arch remove box-good"
    check "Thrown away: gone from the menu and the drive, what is yours stays" vm "! ls ~/.local/share/applications/myos-arch-* ~/.local/share/myos/arch/apps/box-good && ! podman image exists $installed && cat ~/'Arch files'/box-good/mine.txt"
    vm "$arch remove-all"
    check "And all of it" vm 'podman images; [[ -z "$(podman images -aq)" ]] && ! ls ~/.local/share/myos/arch ~/.cache/myos/arch && du -sm ~/.local/share/containers | awk "{print; exit \$1 > 50}"'
    save denied.txt root "journalctl -b --no-pager | grep -iE 'avc:.*denied|SELINUX_ERR' | tail -40"
    save said.txt vm "cat /tmp/said.txt; journalctl --user -b --no-pager -u myos-arch-work.service | tail -200"
    kill "$aur" 2>/dev/null
}

test_full() { # a drive that is full to the last byte. On Windows and on many Linuxes this is where logging in stops working.
    start_modern_vm
    login_ready; no_background_downloads; keys t e s t e r ret
    check "Desktop starts for the full-drive test" wait_for 60 vm "systemctl --user is-active dms.service"
    vm "mkdir -p ~/.local/state/myos; touch ~/.local/state/myos/welcomed"; sleep 10; close_all
    check "Some room is set aside for the day the drive is full" wait_for 90 root "ls /var/lib/myos/spare-room/{1,2,3}"
    root "systemctl stop myos-spare-room.timer" # first without its help while the PC runs
    vm 'cat >~/fill.sh' <<'END'
free=$(df --output=avail -BM ~ | tail -1 | tr -d ' M'); fallocate -l $((free - 200))M ~/big
for n in 1 2 3; do dd if=/dev/zero of=~/big$n bs=1M status=none; sync; done
# Many small files as well. They fill the part where the names of files are kept.
mkdir -p ~/small; end=$((SECONDS + 60)) i=0
while ((SECONDS < end)) && head -c 1500 /dev/urandom >~/small/$i; do i=$((i + 1)); done
# The drive hands out its last pieces one after the other, and the system frees a few MB in between. So until nothing is left.
for n in $(seq 30); do
    cat /dev/zero >~/rest$n; sync; sleep 1
    (($(df --output=avail -BK ~ | tail -1 | tr -d ' K') >= 1024)) || break
done
df -h ~
END
    desk "dms ipc call settings set keyboardNumlock false; sleep 3" >>"$out/log.txt" # something of the person's own
    check "A changed setting is saved" vm 'cp ~/.config/dms/settings.json /run/user/$UID/settings-before; jq -e ".keyboardNumlock == false" ~/.config/dms/settings.json' # the copy is in memory
    save full-fill.txt vm 'bash ~/fill.sh 2>&1'
    # Either the room for files is used up, or the one for names (see spare-room). "df" shows only the first one.
    check "Not even a megabyte can be saved" vm 'df -BK ~ | tail -1; ! head -c 1M /dev/zero >~/more; s=$?; rm -f ~/more; exit $s'
    desk "dms ipc call settings set fontScale 1.1; dms ipc call theme light; sleep 3" >>"$out/log.txt"
    # The new one may be lost: there is no room for it. All the others have to be the same as before.
    settings() { vm 'jq -e --argjson old "$(</run/user/$UID/settings-before)" ". as \$now | \$old | to_entries | length > 0 and all(.key == \"fontScale\" or .value == \$now[.key])" ~/.config/dms/settings.json &&
        jq .fontScale ~/.config/dms/settings.json && jq -e .wallpaperPath ~/.local/state/dms/session.json'; }
    check "Changing a setting then does not lose all of them" settings
    settings_before=$(vm 'cat /run/user/$UID/settings-before')
    boot=$(vm "cat /proc/sys/kernel/random/boot_id"); root "systemctl reboot" >/dev/null 2>&1
    check "It starts with a full drive" wait_for 300 vm "[ \"\$(cat /proc/sys/kernel/random/boot_id)\" != '$boot' ]"
    check "The login screen is there" login_ready
    # On 2026-12-28 niri crashed after this login, and in another run the whole PC stopped: its log waited for room.
    has_room() { root "df --output=avail -BM /var | tail -1 | tee /dev/stderr | awk '{exit !(\$1 + 0 >= 100)}'"; }
    check "The system gave itself room, and nothing of the person is gone" eval 'has_room && root "! ls /var/lib/myos/spare-room/1" && vm "ls ~/big ~/big1"'
    # On 2026-12-28 there were 257 MB for files and nothing for names: no service could start. So the names count as well.
    save full-stores.txt root "btrfs filesystem usage /var; journalctl -b -u myos-spare-room-start --no-pager"
    check "Small files can be saved again, too" vm 'for i in $(seq 200); do head -c 1500 /dev/urandom >~/small/again$i || exit 1; done; sync'
    sleep 4; keys t e s t e r ret
    check "Logging in works" wait_for 90 vm "systemctl --user is-active dms.service"
    vm 'cat >/run/user/$UID/settings-before' <<<"$settings_before"
    check "The settings are still there after that" settings
    desk "dms ipc call settings set fontScale 1.1; sleep 3" >>"$out/log.txt"
    check "And they can be changed again" vm "jq -e '.fontScale == 1.1' ~/.config/dms/settings.json"
    sleep 10; desk "niri msg action spawn -- /usr/libexec/myos/welcome room"; sleep 12; photo full-1-room
    keys tab tab ret; sleep 6; photo full-2-in-the-bin
    check "A big file can go to the bin" wait_for 20 vm "! test -e ~/big && ls ~/.local/share/Trash/files/big"
    # The list was made again. The bin is the biggest now. The first press only asks.
    keys tab ret; sleep 2; photo full-3-asks; keys ret
    check "Emptying the bin makes room" wait_for 60 vm "sync; df --output=avail -BG ~ | tail -1 | tee /dev/stderr | awk '{exit !(\$1 + 0 >= 2)}'"
    sleep 4; photo full-4-room
    check "The spare room comes back" wait_for 120 root "ls /var/lib/myos/spare-room/{1,2,3}"
    # The same while the PC is running, as when a game downloads.
    vm 'free=$(df --output=avail -BM ~ | tail -1 | tr -d " M"); fallocate -l $((free - 50))M ~/again; cat /dev/zero >~/again1; df -BK ~ | tail -1' >>"$out/log.txt" 2>&1
    check "While it runs, it gives itself room within about a minute" wait_for 150 has_room
    save full.txt root "df -h /var; systemctl --failed --no-pager; journalctl -b -p warning --no-pager | grep -v 'not named after' | tail -50"
}

test_probe() { # only on this branch: where does the time go?
    start_modern_vm; check "Login" login_ready
    wait_for 600 vm "test -s /var/lib/myos/first-boot-done"
    scp "${ssh_opts[@]}" -P "$port" tests/speed-*.py tester@127.0.0.1: >>"$out/log.txt" 2>&1
    root "cp /home/tester/speed-watch.py /var/speed-watch.py; printf '[Unit]\nDefaultDependencies=no\nAfter=local-fs.target\n[Service]\nExecStart=/usr/bin/python3 -I /var/speed-watch.py\n[Install]\nWantedBy=sysinit.target\n' >/etc/systemd/system/speed.service; systemctl enable speed.service" >>"$out/log.txt" 2>&1
    vm "mkdir -p ~/.local/state/myos; touch ~/.local/state/myos/welcomed"
    cat >"$out/cached.sh" <<'END'
# what is in memory of the files on the drive, biggest first
find /usr /etc /run/myos /home/tester /var/lib /var/cache /boot -type f -size +60k -print0 2>/dev/null | xargs -0 fincore -b -n -r -o RES,SIZE,FILE 2>/dev/null | awk '$1>300000{printf "%7.1f of %7.1f MB  ", $1/1e6, $2/1e6; $1=$2=""; print}' | sort -rn | awk '!seen[$0]++' | head -110
END
    vm "cat >cached.sh" <"$out/cached.sh"
    enter() { keys t e s t e r ret; }
    # 1. a login after the first one, quick drive
    reboot_vm; login_ready; sleep 6; enter; sleep 40
    # 2. the same, looked at closely
    reboot_vm; login_ready; sleep 10; root "bash /home/tester/cached.sh" >"$out/a-cached-login.txt" 2>&1
    vm "cat /proc/meminfo | head -8; cat /var/speed.txt" >"$out/a-before.txt"
    enter; sleep 30; root "bash /home/tester/cached.sh" >"$out/b-cached-desktop.txt" 2>&1
    vm "cat /var/speed.txt" >"$out/c-quick.txt"
    root "journalctl -b -o short-monotonic --no-pager | awk -F'[][]' '\$2>3.3 && \$2<9.3' | cut -c1-190" >"$out/d-early.txt" 2>&1
    root "journalctl -b -o short-monotonic --no-pager | awk -F'[][]' '\$2>9.3 && \$2<14' | cut -c1-190" >"$out/d-greeter.txt" 2>&1
    vm "journalctl --user -b -o short-monotonic --no-pager | tail -n 330 | cut -c1-200" >"$out/e-login.txt" 2>&1
    vm "ls -la ~/.cache ~/.cache/fontconfig ~/.cache/quickshell /usr/lib/fontconfig/cache 2>&1 | head -60; time fc-match sans; time fc-match -s sans | wc -l; FC_DEBUG=16 fc-match sans | grep -v '^Fc.*cache:' | head -40; fc-list | wc -l" >"$out/f-fonts.txt" 2>&1
    vm "lsinitrd 2>/dev/null | head -5; ls -la /usr/lib/modules/*/ | head -30; du -shL /etc/selinux/targeted/policy; systemd-analyze dump 2>/dev/null | head -5" >"$out/g-sizes.txt" 2>&1
    # 3. a slow drive, as in an old PC: 100 MB in a second, and 150 places
    slow() { printf 'block_set_io_throttle %s 0 100000000 100000000 0 %s %s\n' "$(printf 'info block\n' | timeout 5 socat - "unix-connect:$out/monitor" | tr -d '\r' | sed -n 's/^\([^ ]*\) (#block.*disk.qcow2.*/\1/p' | head -1)" "$1" "$1" | tee -a "$out/log.txt" | timeout 5 socat - "unix-connect:$out/monitor" >>"$out/log.txt"; }
    slow 150; reboot_vm; login_ready; sleep 20; enter; sleep 60; vm "cat /var/speed.txt; systemd-analyze" >"$out/h-slow.txt" 2>&1
    slow 0
    printf 'block_set_io_throttle %s 0 0 0 0 0 0\n' "$(printf 'info block\n' | timeout 5 socat - "unix-connect:$out/monitor" | tr -d '\r' | sed -n 's/^\([^ ]*\) (#block.*disk.qcow2.*/\1/p' | head -1)" | timeout 5 socat - "unix-connect:$out/monitor" >>"$out/log.txt"
    printf 'info block\n' | timeout 5 socat - "unix-connect:$out/monitor" >>"$out/log.txt"
    T=900 desk "python3 -I speed-apps.py" >"$out/i-apps.txt" 2>&1
}

test_nvidia() { # no NVIDIA card in here, so this proves everything except the picture on a real one
    start_modern_vm
    check "The driver fits this kernel" root 'modinfo -F vermagic nvidia-drm | grep -F "$(uname -r) "'
    # Without a card the driver must load, look for one, and stop with exactly this message.
    root "modprobe nvidia" >>"$out/log.txt" 2>&1
    check "The driver loads and looks for a card" wait_for 20 root 'dmesg | grep -i "NVRM: No NVIDIA.*found"'
    check "The basic driver does not get in the way" root 'grep -q modprobe.blacklist=nouveau /proc/cmdline && ! grep -q "^nouveau " /proc/modules'
    check "The safety fallback is switched on" root 'systemctl is-active myos-nvidia-fallback.service'
    # A laptop with two chips cannot be pretended here, only its answer: no second card, so no line in the menu.
    check "Without a second card, nothing offers to start apps on it" vm "test -x /usr/bin/prime-run && ! /usr/libexec/myos/second-nvidia"
    check "The basic driver can still be loaded when needed" root 'modprobe nouveau && grep "^nouveau " /proc/modules'
    check "The NVIDIA command says there is no card" vm "myos nvidia | grep -q 'no NVIDIA graphics card'"
    save nvidia.txt root 'cat /usr/share/myos/nvidia-version /proc/cmdline; dmesg | grep -i -E "nvrm|nvidia|nouveau"; systemctl list-unit-files "*nvidia*" --no-pager; cat /usr/lib/modprobe.d/*nvidia*; df -h /boot; ls -la /boot/ostree/*; flatpak list'
}

blue_screen() { photo now; [[ "$(convert "$out/now.png" -resize '1x1!' -format '%[fx:b>0.4&&r<0.15&&g<0.15]' info: 2>/dev/null)" == 1 ]]; }
test_nvidia_key() { # with Secure Boot, the PC refuses NVIDIA's driver until its owner allows it on a blue screen before Linux starts
    start_secure_vm
    # There is no card in here, so only the answer "a card for this version" is pretended. Everything else is real.
    local number card='printf "#!/bin/sh\ncat /usr/share/myos/graphics-version\n" >/run/card; chmod 755 /run/card; mount --bind /run/card /usr/libexec/myos/which-graphics'
    root "$card"
    check "The PC refuses the driver as long as nobody allowed it" root '! modprobe nvidia && [ ! -e /sys/module/nvidia ]'
    log_in; no_background_downloads
    check "A message says that one step is missing" wait_for 60 vm "pgrep -af 'notify-send.*one more step'"
    photo nvidia-key-1-message
    desk "niri msg action spawn -- /usr/libexec/myos/welcome driver"; sleep 8; photo nvidia-key-2-page
    keys tab tab ret; sleep 5; photo nvidia-key-3-password; keys t e s t e r ret
    check "The window \"Graphics driver\" asks the PC to allow it" wait_for 40 root "mokutil --list-new | grep -i 'subject:'"
    sleep 2; photo nvidia-key-4-number
    number=$(root "/usr/libexec/myos/graphics-driver allow 2>/dev/null") # a new number, because only the window knows the one it shows
    check "A lost number can be replaced" test "${#number}" = 4
    check "The PC knows that it will ask for it" vm "/usr/libexec/myos/graphics-driver state | tee /dev/stderr | grep -x waiting"
    root "systemctl reboot" >>"$out/log.txt" 2>&1
    check "The blue screen comes, and stays until someone is there" wait_for 90 blue_screen; sleep 15; photo nvidia-key-5-blue-screen
    keys down ret; sleep 2; photo nvidia-key-6-enroll; keys down ret; sleep 2; photo nvidia-key-7-sure
    keys down ret; sleep 2; photo nvidia-key-8-number; keys "${number:0:1}" "${number:1:1}" "${number:2:1}" "${number:3:1}" ret; sleep 2; photo nvidia-key-9-end; keys ret
    check "It starts again after that" wait_for 240 vm true
    root "$card; modprobe nvidia" >>"$out/log.txt" 2>&1
    check "Now the PC accepts the driver" wait_for 20 root 'dmesg | grep -i "NVRM: No NVIDIA.*found"'
    check "It says that the driver is allowed" root '! /usr/libexec/myos/graphics-driver state | grep -x -e key -e waiting && mokutil --test-key /usr/share/myos/nvidia-key.der | grep "already enrolled"'
    save nvidia-key.txt root 'dmesg | grep -i -E "nvrm|nvidia|secure|integrity|lockdown"; mokutil --list-enrolled | grep -i subject; systemctl --failed --no-pager'
}

"test_${area//-/_}"
save crashes.txt root "coredumpctl list --no-pager; for p in \$(coredumpctl list --no-pager --no-legend -q | awk '{print \$5}' | sort -u | head -5); do coredumpctl info --no-pager \$p | cut -c1-200 | head -60; done; journalctl -b --no-pager -o short-precise | grep -B40 'dumped core' | cut -c1-220 | tail -90"
on_purpose=$(cat "$out/crashed-on-purpose" 2>/dev/null || true)
check "No program crashed" root "coredumpctl list --no-pager --no-legend -q 2>/dev/null | awk '\$5 != \"${on_purpose:-none}\"' | (! grep .)"
[[ "$area" == old-pc ]] || save warnings.log root "journalctl -b -p warning --no-pager | tail -150"
exit $((failures > 0))
