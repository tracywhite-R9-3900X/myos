#!/usr/bin/env bash
# Boots the finished OS in a virtual machine and checks that it works, like a user would.
# Usage: boot-test.sh DISK.qcow2 SSH_KEY NEXT_VERSION_IMAGE
# Needs: KVM, qemu, xvfb, imagemagick. Writes report.md and screenshots to ./results.
set -uo pipefail

disk=$1 key=$2 next_image=$3
out=results; mkdir -p "$out"
report="$out/report.md"; failures=0
printf '# Test results\n\n| Check | Result |\n|---|---|\n' >"$report"

note() { printf '| %s | %s |\n' "$1" "$2" | tee -a "$report"; }
check() { # name command...
    local name=$1; shift
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"; else note "$name" "❌ FAIL"; failures=$((failures + 1)); fi
}
ssh_opts=(-i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
    -o ConnectTimeout=5 -o LogLevel=ERROR)
vm() { timeout "${T:-60}" ssh "${ssh_opts[@]}" tester@127.0.0.1 "$@"; }
root() { vm "echo tester | sudo -S -p '' bash -c $(printf %q "$*")"; }
desk() { # run inside the logged-in desktop
    vm "set -a; . <(systemctl --user show-environment | grep -E '^(NIRI_SOCKET|WAYLAND_DISPLAY|DISPLAY)='); set +a; $*"
}
wait_for() { # seconds command...
    local end=$((SECONDS + $1)); shift
    until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || return 1; sleep 3; done
}
photo() { import -display :99 -window root "$out/$1.png" 2>>"$out/log.txt" || true; }

cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
Xvfb :99 -screen 0 1440x900x24 >/dev/null 2>&1 & xvfb=$!
sleep 2
start_vm() { # log name, extra qemu options...
    local log=$1; shift
    DISPLAY=:99 qemu-system-x86_64 -machine q35,accel=kvm -smp 2 -m 4096 "$@" \
        -drive file="$disk",if=virtio,format=qcow2 \
        -device virtio-vga-gl,xres=1280,yres=800 -display sdl,gl=on \
        -device intel-hda -device hda-duplex -usb -device usb-tablet \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
        -serial file:"$out/$log-serial.log" >"$out/$log-qemu.log" 2>&1 & qemu=$!
}
trap 'kill $qemu $xvfb 2>/dev/null; rm -f "$out/vars.fd"' EXIT

# --- Old PCs: BIOS mode and a 2008-era processor. Nothing is saved to the disk (-snapshot).
start_vm old-pc -cpu Nehalem -snapshot
check "Starts on an old PC (BIOS mode)" wait_for 180 vm "test ! -d /sys/firmware/efi"
check "Login screen works on an old PC" wait_for 90 vm "systemctl is-active greetd && pgrep -u greeter -x niri"
sleep 5; photo 0-old-pc
kill "$qemu"; wait "$qemu" 2>/dev/null

# --- Everything from here on runs in modern (UEFI) mode
start_vm main -cpu host \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$out/vars.fd"

if ! wait_for 240 vm true; then
    photo boot-failed; note "Starts up" "❌ FAIL"; tail -40 "$out/main-serial.log" "$out/main-qemu.log"; exit 1
fi
note "Starts up" "✅ pass"

# --- Login screen
check "Login screen is running" wait_for 90 vm "systemctl is-active greetd && pgrep -u greeter -x niri"
sleep 10; photo 1-login
root "echo 'Defaults lecture=never' > /etc/sudoers.d/test; systemctl stop myos-first-boot.service" 2>/dev/null || true   # its downloads would disturb the measurements

# --- Desktop: log in automatically from here on
check "Keyboard layout can be changed" root "localectl set-x11-keymap pt"
root "printf '\n[initial_session]\ncommand = \"niri-session\"\nuser = \"tester\"\n' >> /etc/greetd/config.toml; rm -f /run/greetd.run; systemctl restart greetd"
check "Desktop starts" wait_for 90 vm "systemctl --user is-active niri.service"
check "Bar and menus start" wait_for 90 vm "systemctl --user is-active dms.service"
check "Desktop settings are valid" vm "niri validate"
check "Desktop uses our settings" vm "grep -q /usr/share/myos/niri/defaults.kdl ~/.config/niri/config.kdl"
vm "ls -laR ~/.config/niri; cat ~/.config/niri/config.kdl; systemctl is-enabled sshd.service sshd.socket" >"$out/desktop-settings.txt" 2>&1
check "Desktop uses the chosen keyboard layout" desk "niri msg --json keyboard-layouts | grep -q Portuguese"
sleep 60; photo 2-desktop
vm "awk '/MemTotal/{t=\$2} /MemAvailable/{a=\$2} END{print int((t-a)/1024)}' /proc/meminfo" >"$out/ram.txt" 2>/dev/null
note "Memory in use at idle (goal: 450 to 600 MB)" "$(cat "$out/ram.txt") MB"
root "for p in /proc/[0-9]*; do awk -v n=\$(cat \$p/comm 2>/dev/null) '/^Pss:/{print int(\$2/1024), n}' \$p/smaps_rollup 2>/dev/null; done | sort -rn | head -15" >"$out/ram-by-program.txt"

check "Nothing failed to start" vm 'f=$(systemctl --failed --no-legend --plain); u=$(systemctl --user --failed --no-legend --plain); echo "$f $u"; [ -z "$f$u" ]'
# This test switches sshd on for itself, only while running (see test-disk.toml). So look for anything that
# would switch it on permanently. The build also stops if the image has it enabled.
check "No remote login by default" vm 'f=$(find /etc/systemd/system /usr/lib/systemd/system -path "*.wants/*" -name "sshd.s*"); echo "$f"; [ -z "$f" ]'
check "Never restarts by itself for updates" vm '[ "$(systemctl is-enabled bootc-fetch-apply-updates.timer)" = masked ]'
check "Sound system is running" vm "systemctl --user is-active wireplumber.service"
root "ss -tulpnH" >"$out/open-ports.txt"

# --- Everyday use
desk "niri msg action spawn -- foot; niri msg action spawn -- thunar"; sleep 8; photo 3-apps
check "Terminal and file manager open" desk "niri msg --json windows | jq -e 'map(.app_id | ascii_downcase) | (index(\"foot\") != null) and (any(test(\"thunar\")))'"
check "Switch to floating windows" desk "myos windows floating && niri validate"
desk "niri msg action spawn -- foot --app-id floaty"; sleep 4
check "New windows really float" desk "niri msg --json windows | jq -e 'any(.app_id == \"floaty\" and .is_floating)'"
check "Switch back to tiling" desk "myos windows tiling && niri validate"

# --- Windows program, which also tries to steal a planted secret
vm "mkdir -p ~/.ssh ~/Documents ~/Games/canary; echo SECRET > ~/.ssh/id_test; echo SECRET > ~/Documents/private.txt"
scp -i "$key" -P 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    "$out/canary.exe" tester@127.0.0.1:Games/canary/ >>"$out/log.txt" 2>&1
desk "systemd-run --user --collect --unit=canary -E DISPLAY=\$DISPLAY -E WAYLAND_DISPLAY=\$WAYLAND_DISPLAY myos-run-exe ~/Games/canary/canary.exe" >>"$out/log.txt" 2>&1
# Wait until it worked, or until it gave up.
wait_for 900 vm "grep -qs ran=yes ~/Games/canary/result.txt || ! systemctl --user is-active -q canary"
check "A Windows program runs" vm "grep -q ran=yes ~/Games/canary/result.txt"
sleep 5; photo 4-windows-app
vm "cat ~/Games/canary/result.txt" >"$out/canary.txt" 2>/dev/null
check "It cannot read private files" bash -c "grep -q own_folder=readable $out/canary.txt && grep -q blocked $out/canary.txt && ! grep -q STOLEN $out/canary.txt"
vm "journalctl --user -u canary --no-pager | tail -150; du -sh ~/.local/share/myos/windows/*; ls -la ~/.local/share/myos/windows/master; df -h /var" >"$out/windows-app.log" 2>&1

# --- Update and go back
# Every start has its own ID. Waiting for a new one proves the PC really restarted.
boot_id() { vm "cat /proc/sys/kernel/random/boot_id"; }
is_new_boot() { local now; now=$(boot_id) && [[ -n "$now" && "$now" != "$1" ]]; }
reboot_vm() {
    local before start=$SECONDS
    before=$(boot_id) && [[ -n "$before" ]] || return 1
    root "systemd-run --on-active=2 systemctl reboot" || return 1
    wait_for 300 is_new_boot "$before" || return 1
    echo "Restart took $((SECONDS - start)) seconds"
}
version() { vm "cat /usr/share/myos/test-version 2>/dev/null || echo first"; }
root "printf '[[registry]]\nlocation = \"10.0.2.2:5000\"\ninsecure = true\n' > /etc/containers/registries.conf.d/test.conf"
vm "echo keep-me > ~/Documents/my-file.txt"
T=900 check "Update downloads" root "bootc switch 10.0.2.2:5000/$next_image"
check "Restarts into the new version" reboot_vm
check "New version is running" bash -c "[ '$(version)' = second ]"
check "Going back works" root "myos rollback"
check "Restarts into the old version" reboot_vm
check "Old version is running" bash -c "[ '$(version)' = first ]"
check "Personal files are still there" vm "grep -q keep-me ~/Documents/my-file.txt"
root "bootc status; myos report" >"$out/system.txt" 2>&1
root "journalctl -b -p warning --no-pager | tail -150" >"$out/warnings.log" 2>&1

printf '\n%s\n' "$( ((failures)) && echo "**$failures check(s) failed.**" || echo "**Everything passed.**")" | tee -a "$report"
exit $((failures > 0))
