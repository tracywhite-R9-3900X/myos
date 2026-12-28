#!/usr/bin/env bash
# "Room" on the stick (live/files/usr/share/myos/live/room.py): makes pretend systems on pretend drives smaller, and compares every file.
# Needs sudo, loop devices with partitions, fdisk, btrfs-progs, e2fsprogs, xfsprogs, cryptsetup, ntfs-3g and dosfstools. Takes less than a minute.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d) failures=0
export OTHER_LINUX=$PWD/system_files/usr/share/myos/other-linux.py
room() { sudo --preserve-env=OTHER_LINUX python3 -I live/files/usr/share/myos/live/room.py "$@" 2>>"$work/said.txt"; }
check() { local name=$1; shift; if "$@" >"$work/out.txt" 2>&1; then echo "✅ $name"; else echo "❌ $name"; tail -n 20 "$work/out.txt"; failures=$((failures + 1)); fi; }
trap 'for loop in "${loops[@]}"; do sudo umount "$loop"p* 2>/dev/null; sudo losetup -d "$loop"; done; rm -r "$work"' EXIT
loops=()
drive() { # NAME PARTITIONS-FOR-SFDISK...: a drive of 100 GB. Its path ends up in $loop
    truncate -s 100G "$work/$1.img"; printf '%s\n' "${@:2}" | sfdisk -q "$work/$1.img"
    loop=$(sudo losetup -fP --show "$work/$1.img"); loops+=("$loop"); sudo udevadm settle # or the PC does not see what gets put on it
}
files() { # PARTITION HOW FOLDER: fills it, also at its very end, and remembers what is in there
    local at=$work/at; mkdir -p "$at"
    sudo mount -t "$2" "$1" "$at"; sudo mkdir -p "$at/$3"; for ((i = 0; i < 12; i++)); do head -c 120000000 /dev/urandom | sudo tee "$at/$3/file$i" >/dev/null; done
    sudo rm "$at/$3"/file{1,3,5,7}; (cd "$at" && sudo find . -type f -name 'file*' -exec sha256sum {} +) | sort >"$work/${1##*/}.sums"
    [[ -z "${4:-}" ]] || printf '%s\n' "PRETTY_NAME=\"$4\"" | sudo tee "$at/$3/etc/os-release" >/dev/null
    sudo umount "$at"
}
same() { # PARTITION HOW: is every file still the same?
    local at=$work/at ok; sudo mount -t "$2" -o ro "$1" "$at" || return 1
    (cd "$at" && sudo find . -type f -name 'file*' -exec sha256sum {} +) | sort | cmp - "$work/${1##*/}.sums"; ok=$?; sudo umount "$at"; return $ok
}
# While mkfs is still busy, the PC may look at a partition already, and then keep "nothing in there" for good. On a real PC, whatever is on
# the drive was there before the PC started. So everything gets looked at again, like then.
look_again() { sudo udevadm trigger --action=change --settle "$loop"p*; sudo udevadm settle; }
of() { room info | tee "$work/info.json" | jq -r --arg part "$1" ".parts[] | select(.part == \$part) | $2"; }
size=$((60 * 1000 ** 3 / 1048576 * 1048576))
start_of() { sudo sfdisk --dump "$1" | sed "s/size=[^,]*,//"; }

# --- Arch on btrfs, in a part called "@", with the partition for starting in front of it. As on many new PCs.
drive arch 'label: gpt' 'size=300M, type=U' 'type=L, name=root'; arch=$loop
sudo mkfs.btrfs -q "${arch}p2"; mkdir -p "$work/at"; sudo mount "${arch}p2" "$work/at"; sudo btrfs -q subvolume create "$work/at/@"; sudo mkdir -p "$work/at/@/etc"; sudo umount "$work/at"
files "${arch}p2" btrfs @ "Arch Linux"
look_again
# --- Ubuntu on ext4, on an old PC
drive ubuntu 'label: dos' 'start=2048, type=83, bootable'; ubuntu=$loop
sudo mkfs.ext4 -q "${ubuntu}p1"; sudo mount "${ubuntu}p1" "$work/at"; sudo mkdir -p "$work/at/etc"; sudo umount "$work/at"; files "${ubuntu}p1" ext4 . "Ubuntu 26.04 LTS"
look_again
# --- Windows, with its small partition for repairs behind it
drive windows 'label: gpt' 'size=100M, type=U' 'size=16M' 'size=90G, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="Basic data partition"' 'size=600M, type=DE94BBA4-06D1-4D40-A16A-BFD50179D6AC'; windows=$loop
sudo mkfs.ntfs -Q -q "${windows}p3" 2>/dev/null; files "${windows}p3" ntfs-3g Windows
look_again

for one in "$arch p2 btrfs Arch Linux" "$ubuntu p1 ext4 Ubuntu 26.04 LTS" "$windows p3 ntfs-3g Windows"; do
    read -r disk part how name <<<"$one"; part=$disk$part
    before=$(start_of "$disk")
    check "$name: found with its name" test "$(of "$part" .name)" = "$name"
    check "$name: nothing speaks against it" test "$(of "$part" '.problem // "none"')" = none
    check "$name: the drive is not touched by looking" same "$part" "$how"
    room make "$part" "$size" >"$work/make.txt"
    check "$name: gets smaller" test "$(tail -n 1 "$work/make.txt" | jq .done)" = true
    check "$name: the partition has exactly the new size" test "$(sudo blockdev --getsize64 "$part")" = "$size"
    check "$name: everything else about the partitions stayed" test "$(start_of "$disk")" = "$before"
    check "$name: every file is the same" same "$part" "$how"
    case "$how" in
        btrfs) check "$name: no errors" sudo btrfs check --readonly "$part" ;;
        ext4) check "$name: no errors" sudo e2fsck -fn "$part" ;;
        *) check "$name: no errors" sudo ntfsresize --force --info --no-progress-bar "$part" ;;
    esac
    check "$name: now there is room" test "$(tail -n 1 "$work/make.txt" | jq '.room > 30e9')" = true
done
check "Afterwards there is nothing left to ask about them" test "$(room info | jq --args '[.parts[] | select(.disk | IN($ARGS.positional[]))] | length' "${loops[@]}")" = 0

check "Drives with four parts, and the new and the old way of starting" tests/check-room-rules.py

# --- When it must not do anything
drive asleep 'label: gpt' 'type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7'; asleep=${loop}p1
sudo mkfs.ntfs -Q -q "$asleep" 2>/dev/null; sudo mount -t ntfs-3g "$asleep" "$work/at"; sudo mkdir "$work/at/Windows"
{ printf HIBR; head -c 100000 /dev/zero; } | sudo tee "$work/at/hiberfil.sys" >/dev/null; sudo umount "$work/at"
look_again
check "A Windows that only sleeps is left alone" test "$(of "$asleep" .problem)" = windows-asleep
check "Also when someone asks for it anyway" test "$(room make "$asleep" "$size" | jq -r .problem)" = windows-asleep
check "And its partition did not change" test "$(sudo blockdev --getsize64 "$asleep")" -gt 99000000000
sudo mount -t ntfs-3g -o remove_hiberfile "$asleep" "$work/at"; sudo umount "$work/at"; sudo ntfsfix "$asleep" >/dev/null
check "Neither is one that was not shut down properly" test "$(of "$asleep" .problem)" = windows-asleep
drive full 'label: gpt' 'type=L'; full=${loop}p1
sudo mkfs.btrfs -q "$full"; sudo mount "$full" "$work/at"; sudo mkdir "$work/at/etc"; echo 'PRETTY_NAME="CachyOS"' | sudo tee "$work/at/etc/os-release" >/dev/null
sudo fallocate -l 70G "$work/at/games"; sudo umount "$work/at"
look_again
check "A full one says so" test "$(of "$full" .problem)" = full
check "A size that does not fit is refused" test "$(room make "$full" 40000000000 | jq -r .problem)" = full
drive fixed 'label: gpt' 'size=40G, type=L' 'type=L'; fixed=$loop
sudo mkfs.xfs -q "${fixed}p1"; sudo mount "${fixed}p1" "$work/at"; sudo mkdir "$work/at/etc"; echo 'PRETTY_NAME="Rocky Linux"' | sudo tee "$work/at/etc/os-release" >/dev/null; sudo umount "$work/at"
echo secret | sudo cryptsetup luksFormat -q --pbkdf pbkdf2 --iter-time 1 "${fixed}p2"
look_again
check "One that cannot get smaller says so" test "$(of "${fixed}p1" '.name + " " + .problem')" = "Rocky Linux fixed"
check "A locked one says so" test "$(of "${fixed}p2" .problem)" = locked
drive linux-asleep 'label: gpt' 'size=4G, type=S' 'type=L'; asleep=$loop
sudo mkswap -q "${asleep}p1"; printf 'S1SUSPEND\0' | sudo dd of="${asleep}p1" bs=1 seek=4086 conv=notrunc status=none
sudo mkfs.ext4 -q "${asleep}p2"; sudo mount "${asleep}p2" "$work/at"; sudo mkdir "$work/at/etc"; echo 'PRETTY_NAME="Debian"' | sudo tee "$work/at/etc/os-release" >/dev/null; sudo umount "$work/at"
look_again
check "A Linux that only sleeps is left alone" test "$(of "${asleep}p2" .problem)" = asleep
[[ $failures -eq 0 ]] || { cat "$work/said.txt"; jq . "$work/info.json"; sudo lsblk -b -o PATH,TYPE,RM,RO,HOTPLUG,SIZE,MODEL,PTTYPE,FSTYPE,MOUNTPOINTS; for loop in "${loops[@]}"; do sudo sfdisk --list-free --bytes "$loop"; done; }
exit $((failures > 0))
