#!/usr/bin/env bash
# Starts the ISO, presses "Install" on its desktop, clicks through the installer, restarts, and checks the
# installed system. Usage: install-test.sh WAY ISO KEY
#   modern   on the empty drive of a modern PC with Secure Boot on       old-pc   the same on an old BIOS PC
#   windows  next to a (pretend) Windows that fills the drive, so our page "Room" has to make room first
#   linux    next to a (pretend) Linux, in the free space of the same drive
#   old-linux        the same on an old BIOS PC, where the drive has the new kind of partition list (GPT)
#   old-full-linux   next to a (pretend) Linux that fills the drive of an old BIOS PC
# "windows" and "old-full-linux" start from a Ventoy stick, one in UEFI and one in BIOS mode. The others from a stick with only our ISO.
# Each way pretends to have another NVIDIA card, and must end up with the version for that card.
# There is always a second drive with files on it, which must not change.
# Needs KVM, qemu, xvfb, imagemagick, ntfs-3g, node with playwright-core, and Chrome. VENTOY=folder of the unpacked Ventoy download.
set -uo pipefail
way=$1 iso=$(realpath "$2") key=$3 how=erase-all size=50G full=
case "$way" in
    modern) n=4 card="RTX 4090" number=2684 version=nvidia ;;
    old-pc) n=5 card="GT 710" number=128b version=latest ;;
    windows) n=6 how=use-free-space size=100G full=vda3 card="GTX 1080 Ti" number=1b06 version=nvidia-lts ;;
    linux) n=7 how=use-free-space card="RTX 3060" number=2503 version=nvidia ;;
    old-linux) n=8 how=use-free-space card="GTX 660" number=11c0 version=latest ;;
    old-full-linux) n=9 how=use-free-space size=100G full=vda1 card="GTX 1660" number=2184 version=nvidia ;;
    *) echo "unknown way: $way" >&2; exit 2 ;;
esac
port=$((2240 + n)) web=$((8240 + n)) screen=:$((100 + n)) out=results/install-$way failures=0
mkdir -p "$out"; report=$out/report.md; : >"$report"

note() { printf '| %s (%s) | %s |\n' "$1" "$way" "$2" | tee -a "$report"; }
check() { local name=$1; shift; echo "=== $name" >>"$out/log.txt"
    if "$@" >>"$out/log.txt" 2>&1; then note "$name" "✅ pass"; else note "$name" "❌ FAIL"; failures=$((failures + 1)); fi; }
root() { timeout 60 ssh -i "$key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR -p "$port" root@127.0.0.1 "$@"; }
wait_for() { local end=$((SECONDS + $1)); shift; until "$@" >/dev/null 2>&1; do ((SECONDS < end)) || return 1; sleep 3; done; }
photo() { import -display "$screen" -window root "$out/$1.png" 2>/dev/null && convert "$out/$1.png" -trim +repage "$out/$1.png" 2>/dev/null; }
live() { root "s=\$(ls /run/user/*/niri.*.sock | head -n1); NIRI_SOCKET=\$s $*"; }
window() { live "niri msg --json windows" | jq -e --arg a "$1" 'any((.app_id // "") + " " + (.title // "") | test($a; "i"))'; }
keys() { printf 'sendkey %s\n' "$@" | timeout 10 socat - "unix-connect:$out/monitor" >/dev/null; sleep 1; }

# --- Two drives
truncate -s "$size" "$out/target.raw"
files_in() { # HOW NUMBER: for the ways where the partition gets smaller. Every file in there, and whether the file system is in order
    loop=$(sudo losetup -fP --show "$(realpath "$out/target.raw")"); mkdir -p "$out/mnt"
    if [[ "$1" == btrfs ]]; then sudo btrfs check --readonly "${loop}p$2" >/dev/null 2>&1 || echo "errors: $RANDOM"
    else sudo ntfsresize --force --info --no-progress-bar "${loop}p$2" >/dev/null 2>&1 || echo "errors: $RANDOM"; fi
    sudo mount -t "$1" -o ro "${loop}p$2" "$out/mnt" && (cd "$out/mnt" && sudo find . -type f -exec sha256sum {} + | sort)
    sudo umount "$out/mnt"; sudo losetup -d "$loop"
}
if [[ "$way" == windows ]]; then
    sudo sgdisk -n1:0:+260M -t1:ef00 -n2:0:+16M -t2:0c01 -n3:0:0 -t3:0700 "$out/target.raw" >/dev/null
    loop=$(sudo losetup -fP --show "$(realpath "$out/target.raw")")
    mkdir -p "$out/mnt"
    sudo mkfs.vfat -F32 -n SYSTEM "${loop}p1" >/dev/null; sudo mkfs.ntfs -Q -q -L Windows "${loop}p3" >/dev/null
    sudo mount "${loop}p1" "$out/mnt"; sudo mkdir -p "$out/mnt/EFI/Microsoft/Boot"
    tests/pretend-windows.sh program "$out/windows.efi"; sudo cp "$out/windows.efi" "$out/mnt/EFI/Microsoft/Boot/bootmgfw.efi"
    windows_start=$(sudo sha256sum <"$out/mnt/EFI/Microsoft/Boot/bootmgfw.efi"); sudo umount "$out/mnt"
    sudo mount -t ntfs-3g "${loop}p3" "$out/mnt"; sudo mkdir -p "$out/mnt/Windows/System32" "$out/mnt/Users/Me/Pictures"
    head -c 30000000 /dev/urandom | sudo tee "$out/mnt/Users/Me/Pictures/cat.jpg" >/dev/null; sudo umount "$out/mnt"
    sudo losetup -d "$loop"
fi
linux_files() { # the part with the other Linux
    loop=$(sudo losetup -fP --show "$(realpath "$out/target.raw")")
    sudo sha256sum <"${loop}p2"
    sudo losetup -d "$loop"
}
case "$way" in
    linux) tests/pretend-linux.sh modern "$out/target.raw" 50G 12G >/dev/null; linux_files=$(linux_files) ;;
    old-linux) tests/pretend-linux.sh old-gpt "$out/target.raw" 50G 12G >/dev/null; linux_files=$(linux_files) ;;
    old-full-linux)
        tests/pretend-linux.sh old "$out/target.raw" 100G 99G >/dev/null
        # With two more parts, for swap and files. So only one of the four places on such a drive is left, and the installer needs two.
        printf 'size=300M, type=82\nsize=300M, type=83\n' | sfdisk -q --append "$out/target.raw"
        full_files=$(files_in btrfs 1) ;;
    windows) full_files=$(files_in ntfs-3g 3) ;;
esac
start_before=$(head -c 440 "$out/target.raw" | sha256sum) # what an old PC starts from
start_part=$(dd if="$out/target.raw" bs=1M skip=1 count=1 status=none | sha256sum) # and with a GPT, its first partition goes on
truncate -s 1G "$out/other.raw"; mkfs.ext4 -q -L MY-FILES "$out/other.raw"
other=$(sha256sum <"$out/other.raw")

machine=(-cpu Nehalem)
if [[ "$way" != old-* ]]; then
    # The pretend Windows and Linux are not signed by Microsoft, so with those Secure Boot is off.
    firmware=/usr/share/OVMF/OVMF_CODE_4M.fd vars=/usr/share/OVMF/OVMF_VARS_4M.fd secure=()
    if [[ "$way" == modern ]]; then
        firmware=/usr/share/OVMF/OVMF_CODE_4M.ms.fd vars=/usr/share/OVMF/OVMF_VARS_4M.ms.fd
        secure=(-machine smm=on -global ICH9-LPC.disable_s3=1 -global "driver=cfi.pflash01,property=secure,value=on")
    fi
    cp "$vars" "$out/vars.fd"
    machine=(-cpu host "${secure[@]}" -drive "if=pflash,format=raw,readonly=on,file=$firmware" -drive "if=pflash,format=raw,file=$out/vars.fd")
fi
# Neither system has remote login. The virtual PC hands over a key and switches it on, for this run only.
secret() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(base64 -w0)"; }
login=$(secret ssh.authorized_keys.root <"$key.pub")
start=$(printf '[Unit]\nWants=sshd.service\n' | secret systemd.unit-dropin.multi-user.target)
pretend=$(secret systemd.unit-dropin.myos-live-graphics.service <<UNIT
[Service]
Environment=PCI_DEVICES=/run/pretend
ExecStartPre=/bin/sh -c 'mkdir -p /run/pretend/card; cd /run/pretend/card; echo 0x10de >vendor; echo 0x$number >device; echo 0x030000 >class'
UNIT
)
Xvfb "$screen" -screen 0 2080x1300x24 >/dev/null 2>&1 & xvfb=$!
sleep 2
start_pc() { # name for the logs, then extra options for qemu
    local name=$1; shift
    DISPLAY=$screen qemu-system-x86_64 -machine q35,accel=kvm -smp 4 -m 5120 "${machine[@]}" \
        -smbios "$login" -smbios "$start" -smbios "$pretend" -monitor "unix:$out/monitor,server,nowait" \
        -drive file="$out/target.raw",if=none,id=target,format=raw,discard=unmap -device virtio-blk-pci,drive=target,bootindex=2 \
        -drive file="$out/other.raw",if=none,id=other,format=raw -device virtio-blk-pci,drive=other \
        -device virtio-vga-gl,xres=1280,yres=800 -display sdl,gl=on -device intel-hda -device hda-duplex \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$port"-:22 \
        -serial file:"$out/$name-serial.log" "$@" >"$out/$name-qemu.log" 2>&1 & qemu=$!
}
if [[ "$full" != "" ]]; then # as many people do it, and their one stick stays a normal stick
    tests/ventoy-stick.sh "$iso" "$out/stick.raw" >"$out/ventoy.txt" 2>&1 || { tail -20 "$out/ventoy.txt"; note "Makes a Ventoy stick" "❌ FAIL"; exit 1; }
    iso=$out/stick.raw
fi
stick=(-device qemu-xhci -drive "file=$iso,if=none,id=stick,format=raw,snapshot=on")
if [[ "$way" == old-* || "$way" == linux ]]; then
    # The other Linux would start first, and an old BIOS only tries one drive. The person picks the stick in the PC's own menu, and pulls
    # it out for the restart.
    start_pc stick "${stick[@]}" -device usb-storage,drive=stick,removable=on,bootindex=1 -no-reboot
else
    # The drive starts first, once there is something on it. Until then the stick does. The stick stays in.
    start_pc stick "${stick[@]}" -device usb-storage,drive=stick,removable=on,bootindex=3
fi
tunnel=
trap 'kill $qemu $xvfb $tunnel 2>/dev/null; rm -f "${out:?}/target.raw" "${out:?}/other.raw" "${out:?}/stick.raw" "${out:?}/vars.fd"' EXIT

wait_for 420 root "test -d /run/initramfs/live" || { photo stuck; note "Starts" "❌ FAIL"; tail -30 "$out/stick-serial.log"; exit 1; }
check "Asks whether to try or install" wait_for 120 window "org.myos.welcome"
sleep 8; photo 1-try-or-install
secure_boot() { root 'od -An -t u1 -j 4 /sys/firmware/efi/efivars/SecureBoot-* | tee /dev/stderr | grep -w 1'; }
if [[ "$way" == modern ]]; then check "It starts with Secure Boot, and Secure Boot is really on" secure_boot; fi
check "That window opens in the middle, not at the edge" live "niri msg --json windows | jq -e 'any(.app_id == \"org.myos.welcome\" and .is_floating)'"
check "It picks the driver for a $card" root "grep -qx $version /run/myos/graphics"
if [[ "$version" != latest ]]; then
    check "NVIDIA's driver is ready while trying it" root 'modinfo nvidia-drm && ldconfig -p | grep libEGL_nvidia && grep -q "blacklist nouveau" /run/modprobe.d/myos-live-graphics.conf'
fi
check "Nothing failed to start while trying it" root 'f=$(systemctl --failed --no-legend --plain); echo "$f"; [ -z "$f" ]'
check "Trying it does not change the clock in the PC" root 'systemctl is-active chronyd && ! grep -r ^rtcsync /etc/chrony.conf /etc/chrony.d /run/chrony-dhcp 2>/dev/null'
if [[ "$way" == old-pc ]]; then # from the button "Install" back to "Português", and to "Install" again
    keys shift-tab shift-tab shift-tab shift-tab ret; sleep 2; photo 1-portuguese; keys tab tab tab tab
    check "The buttons change the language of these pages" root 'grep -x pt /run/user/1000/myos-live-language'
fi
root "/usr/libexec/myos/live-keyboard set gr"
check "With a keyboard without Latin letters, the English one stays too" root "localectl | grep 'X11 Layout: us,gr' && /usr/libexec/myos/live-keyboard list | grep -o '\"now\": \"Greek\", \"two\": true'"
root "/usr/libexec/myos/live-keyboard set pt" # what the keyboard button in that window does
keys ret
if [[ "$full" != "" ]]; then
    check "Before the installer, it sees that another system fills the drive, and offers to make room" wait_for 60 window "org.myos.welcome Make room"
    sleep 3; photo 2-room
    check "Until then, nothing on the drive changed" [ "$(root "lsblk -bnro SIZE /dev/$full")" -gt 90000000000 ]
    keys shift-tab ret # "Make room"
    check "Then there is room, with a word about what to pick in the installer" wait_for 300 window "org.myos.welcome Room is made"
    sleep 2; photo 2-room-made
    root "lsblk -b; sfdisk --list-free /dev/vda; journalctl -b --no-pager -u myos-room | tail -40" >>"$out/log.txt" 2>&1
    check "The partition is smaller now, and still has the most" [ "$(root "lsblk -bnro SIZE /dev/$full")" -lt 80000000000 ]
    keys ret # "Open the installer"
fi
sleep 4; photo 2-opening
check "The first window stays and says that the installer is coming" window "org.myos.welcome"
# The installer calls its window "liveinst".
check "The button opens the installer" wait_for 150 window "liveinst"
check "The PC cannot fall asleep while the installer is open, also not with the lid closed" root 'systemd-inhibit --list; busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager BlockInhibited | grep sleep | grep handle-lid-switch'
check "And the screen stays on" root 'd=$(dirname "$(ls /run/user/*/niri.*.sock | head -n1)"); runuser -u "$(stat -c %U "$d")" -- env XDG_RUNTIME_DIR="$d" WAYLAND_DISPLAY=wayland-1 dms ipc call inhibit status | tee /dev/stderr | grep enabled'
check "Then the first window goes away" wait_for 10 bash -c "$(declare -f root live window); key=$key port=$port; ! window org.myos.welcome"
sleep 15; photo 2-installer
ssh -i "$key" -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -N -L "127.0.0.1:$web:127.0.0.1:80" root@127.0.0.1 & tunnel=$!
sleep 3
node live/tests/installer-robot.js "http://127.0.0.1:$web/cockpit/@localhost/anaconda-webui/index.html" "$out" "$how" vda | tee "$out/robot.txt"
robot=${PIPESTATUS[0]}
photo 3-installer-end
check "Installing works" [ "$robot" = 0 ]
check "It knows the keyboard chosen on the desktop" grep -qE "Keyboard: .*(pt|Portuguese)" "$out/robot.txt"
check "It guesses the time zone from the keyboard" grep -q "Timezone Europe/Lisbon" "$out/robot.txt"
check "It does not ask a website where the PC is" root 'l=$(cat /tmp/anaconda.log; journalctl -b --no-pager); l=$(grep Geoloc <<<"$l"); echo "$l"; grep -q "skipping because no provider was set" <<<"$l" && ! grep -q "starting lookup" <<<"$l"'
check "No warnings that a person cannot do anything about" bash -c '! grep "^Warned" "$1"' - "$out/robot.txt"
check "With two drives, it does not pick one by itself" grep -qE "Chosen by itself: *$" "$out/robot.txt"
check "It does not offer the USB stick as a place to install" bash -c 'line=$(grep "^Offered:" "$1") && ! grep -q sda <<<"$line"' - "$out/robot.txt"
if [[ "$robot" == 0 ]]; then
    check "Afterwards it says that it is installed, and how to go on" wait_for 60 window "org.myos.welcome Instal(led|ado)"
    sleep 4; photo 3-installed
fi
root 'journalctl -b --no-pager -t liveinst -t anaconda | tail -150; tail -n 150 /tmp/anaconda.log; tail -n 60 /tmp/storage.log; tail -n 80 /tmp/program.log; free -m; df -h' >"$out/installer.txt" 2>&1

[[ "$robot" != 0 ]] || keys ret # "Restart now"
if [[ "$robot" == 0 && ( "$way" == old-* || "$way" == linux ) ]]; then
    check "The restart button restarts" wait_for 120 bash -c "! kill -0 $qemu 2>/dev/null"
    kill "$tunnel" 2>/dev/null
    start_pc installed
fi
if [[ "$robot" == 0 ]]; then
    check "The installed system starts after the restart button" wait_for 300 root "test ! -d /run/initramfs/live && systemctl is-active greetd"
    sleep 20; photo 4-installed
    if [[ "$way" == old-* ]]; then check "It really used BIOS mode" root "test ! -d /sys/firmware/efi"
    else check "It really used UEFI mode" root "test -d /sys/firmware/efi"; fi
    check "The language chosen in the installer exists" root '. /etc/locale.conf; echo "$LANG: $(LANG=$LANG locale charmap 2>&1)"; [ -n "$LANG" ] && locale -a | grep -ix "${LANG/UTF-8/utf8}"'
    check "Keyboard is kept" root "localectl | grep -q 'X11 Layout: pt'"
    if [[ "$way" == windows ]]; then check "Both show the right time: the clock in the PC is kept as Windows keeps it" root "timedatectl; timedatectl show -p LocalRTC | grep -x LocalRTC=yes"
    else check "The clock in the PC is kept in UTC" root "timedatectl; timedatectl show -p LocalRTC | grep -x LocalRTC=no"; fi
    check "The PC has our name" root '. /etc/os-release; echo "$(uname -n), expected $DEFAULT_HOSTNAME"; [ "$(uname -n)" = "$DEFAULT_HOSTNAME" ]'
    if [[ "$way" == old-*linux ]]; then
        check "What started the PC before is kept, and only for root" root "ls -laZ /var/lib/myos/before; cat /var/lib/myos/before/drives.txt; [ \"\$(head -c 440 /var/lib/myos/before/vda.img | sha256sum)\" = '$start_before' ] && [ \"\$(stat -c %a /var/lib/myos/before)\" = 700 ]"
        if [[ "$way" == old-linux ]]; then
            check "So is the small partition that it started from" root "sfdisk -l /dev/vda; [ \"\$(sha256sum </var/lib/myos/before/vda1.img)\" = '$start_part' ]"
        fi
    fi
    check "Our desktop settings are in the new home" root "grep -q /usr/share/myos ~tester/.config/niri/config.kdl && test -f ~tester/.config/dms/settings.json"
    check "The person can use sudo" root "id -nG tester | grep -qw wheel"
    check "Installed: the version for a $card, and updates for it from our project" root "bootc status --json | tee /dev/stderr | jq -e '.spec.image.image | startswith(\"ghcr.io/\") and endswith(\":$version\")'"
    if [[ "$version" != latest ]]; then check "NVIDIA's driver is installed" root 'modinfo -F version nvidia | grep -Fxf /usr/share/myos/nvidia-version'; fi
    check "Protection between programs is on" root '[ "$(getenforce)" = Enforcing ]'
    # What the login screen and the app downloads write gets its label from the running system, on every PC. The rest is ours.
    check "Everything has its right security label" root 'l=$(restorecon -nRv -e /var/lib/greeter -e /var/lib/flatpak /etc /home /root /var/lib 2>/dev/null | head -20); echo "$l"; [ -z "$l" ]'
    check "Nothing failed to start" root 'f=$(systemctl --failed --no-legend --plain); echo "$f"; [ -z "$f" ]'
    check "Nothing of the try-out is left" root '! id live && ! rpm -q anaconda-live && ! test -e /usr/share/myos/live'
    if [[ "$way" == windows ]]; then
        check "Windows is in the start menu" root 'cat /run/myos/windows /boot/grub2/custom.cfg; grep -q bootmgfw.efi /boot/grub2/custom.cfg'
    elif [[ "$way" == *linux ]]; then
        check "The other Linux is in the start menu, with its name" root 'cat /boot/grub2/custom.cfg; grep -F "menuentry \"Arch Linux\"" /boot/grub2/custom.cfg'
    fi
    root 'bootc status; lsblk -f; cat /proc/cmdline; localectl; systemctl --failed --no-pager; df -h; efibootmgr; journalctl -b -p warning --no-pager | tail -40' >"$out/system.txt" 2>&1
fi
# The start menu fills the screen with text on black, and its chosen line is a white bar.
menu_on_screen() {
    photo now
    [[ "$(convert "$out/now.png" -colorspace Gray -format '%[fx:int(100*mean)]' info: 2>/dev/null || echo 99)" -lt 12 ]] &&
        convert "$out/now.png" -colorspace Gray -resize '20x60!' -threshold 30% txt:- 2>/dev/null |
        awk -F'[,:]' '/#FFFFFF|gray\(255\)|white/ {n[$2]++} END {for (line in n) if (n[line] >= 18) found = 1; exit !found}'
}
if [[ "$robot" == 0 && "$way" =~ ^(windows|linux|old-linux|old-full-linux)$ ]]; then
    case "$way" in windows) other_name=Windows says="PRETEND WINDOWS HAS STARTED" ;; *) other_name="The other Linux" says="PRETEND LINUX HAS STARTED" ;; esac
    # The menu is there for five seconds only, so wait until it is really there. One key stops its countdown and goes to the last line.
    root "systemctl reboot" >/dev/null 2>&1
    for ((i = 0; i < 300; i++)); do if menu_on_screen; then break; fi; sleep 0.2; done
    keys end; sleep 8 # longer than the menu waits when nobody presses a key
    photo 5-start-menu; keys ret
    check "$other_name starts from there" wait_for 60 grep -aq "$says" "$out"/*-serial.log
    photo 6-the-other-one
    kill "$qemu" # there is nothing in the pretend one that could be shut down
fi
root "systemctl poweroff" >/dev/null 2>&1; wait_for 90 bash -c "! kill -0 $qemu 2>/dev/null"
kill "$qemu" 2>/dev/null; sleep 1
check "The other drive did not change at all" [ "$other" = "$(sha256sum <"$out/other.raw")" ]
if [[ "$way" == windows ]]; then
    loop=$(sudo losetup -fP --show "$(realpath "$out/target.raw")")
    sudo mount -o ro "${loop}p1" "$out/mnt"
    check "The files that start Windows are still there" [ "$windows_start" = "$(sudo sha256sum <"$out/mnt/EFI/Microsoft/Boot/bootmgfw.efi")" ]
    sudo find "$out/mnt" -type f | tee -a "$out/log.txt" >/dev/null; sudo umount "$out/mnt"; sudo losetup -d "$loop"
fi
if [[ "$full" != "" ]]; then
    if [[ "$way" == windows ]]; then now=$(files_in ntfs-3g 3); else now=$(files_in btrfs 1); fi
    diff <(echo "$full_files") <(echo "$now") >>"$out/log.txt"
    check "Every file of the other system is the same, and its file system has no errors" [ "$full_files" = "$now" ]
elif [[ "$way" == *linux ]]; then
    check "The other Linux and its files did not change at all" [ "$linux_files" = "$(linux_files)" ]
    if [[ "$way" == linux ]]; then
        loop=$(sudo losetup -fP --show "$(realpath "$out/target.raw")"); mkdir -p "$out/mnt"; sudo mount -o ro "${loop}p1" "$out/mnt"
        check "What starts the other Linux is still there" test -s "$out/mnt/EFI/arch/grubx64.efi"
        sudo find "$out/mnt" -type f -printf '%s %P\n' | tee -a "$out/log.txt" >/dev/null; sudo umount "$out/mnt"; sudo losetup -d "$loop"
    fi
fi
exit $((failures > 0))
