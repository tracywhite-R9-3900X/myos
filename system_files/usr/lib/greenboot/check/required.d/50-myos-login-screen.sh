#!/usr/bin/bash
# Does a new version work on this PC? If not, the PC restarts and goes back to the version before it.
# Only the first start of a new version is judged. At any other start there is nothing to go back
# from, and restarting would only make things worse.
set -u

if ! grub2-editenv /boot/grub2/grubenv list | grep -qE '^greenboot_(next_deployment_id|rollback_trigger)='; then
    echo "Not the first start of a new version, so there is nothing to judge."
    exit 0
fi

# The login screen (or a desktop, for people who log in automatically) and the network service.
# Without those, nobody can use the PC or get the next update. The internet itself does not count:
# being offline is not a broken update.
working() {
    pid=$(pgrep -o -x niri) && systemctl is-active -q greetd.service NetworkManager.service && ! black
}
# With a broken graphics driver, all of that runs and the screen stays black. Only judge that on a PC where an
# earlier version did show a picture. check-picture remembers it.
black() {
    [[ -e /var/lib/myos/picture-seen ]] || return 1
    /usr/libexec/myos/has-picture; (($? == 1))
}

dark=0
for ((second = 0; second < 180; second += 3)); do
    if working; then
        # Something that keeps crashing and starting again does not count as working.
        first=$pid; sleep 15
        if working && [[ "$pid" == "$first" ]]; then
            echo "The new version works: the login screen is up and stays up."
            exit 0
        fi
    fi
    if systemctl is-failed -q greetd.service; then break; fi
    if black; then dark=$((dark + 1)); else dark=0; fi
    if ((dark >= 15)); then
        echo "The new version does not work on this PC: the screen stays black." >&2
        exit 1
    fi
    sleep 3
done
echo "The new version does not work on this PC: no login screen." >&2
exit 1
