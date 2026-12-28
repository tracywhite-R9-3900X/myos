# Only on the branch for trying things: the installed system gets the newest published version from the real server, like at someone's home.
root "printf '\n[initial_session]\ncommand = \"niri-session\"\nuser = \"tester\"\n' >> /etc/greetd/config.toml; rm -f /run/greetd.run; systemctl restart greetd"
desktop() { root "systemctl --user -M tester@ is-active niri.service && systemctl --user -M tester@ is-active dms.service"; }
check "UPDATE: the desktop opens before the update" wait_for 120 desktop
sleep 40; photo u1-before
root 'cat ~tester/.local/state/myos/news-seen; bootc status; systemctl list-timers --no-pager; cat /var/lib/myos/last-look; df -h /; cat /etc/myos-version 2>/dev/null; grep -m1 ^[0-9] /usr/share/myos/whats-new; journalctl -b --no-pager -u "myos-*" | tail -40' >"$out/update-1-before.txt" 2>&1
from=$(root "bootc status --json | jq -r .status.booted.image.imageDigest"); SECONDS_BEFORE=$SECONDS
root "systemctl start --no-block myos-look-for-updates.service"
staged() { root "bootc status --json | jq -e '.status.staged.image.imageDigest // empty'"; }
check "UPDATE: \"Look now\" fetches the new version from the real server" wait_for 1500 staged
echo "It took $((SECONDS - SECONDS_BEFORE)) seconds" | tee "$out/update-2-time.txt"
sleep 30; photo u2-fetched
root 'cat /var/lib/myos/last-look; /usr/libexec/myos/updates info; journalctl -b --no-pager -u myos-look-for-updates -u myos-auto-update | tail -60; df -h / /boot' >"$out/update-3-fetched.txt" 2>&1
root "systemctl reboot" >/dev/null 2>&1; sleep 20
new_version() { root "bootc status --json | jq -e --arg from $from '.status.booted.image.imageDigest != \$from'"; }
check "UPDATE: after a restart the new version runs" wait_for 300 new_version
check "UPDATE: its desktop opens" wait_for 120 desktop
sleep 25; photo u3-after; sleep 20; photo u4-after
check "UPDATE: a message says what changed" root "find ~tester/.cache -name notification_history.json -exec cat {} + | grep -oi 'NVIDIA card and Secure Boot'"
check "UPDATE: nothing failed to start" root 'f=$(systemctl --failed --no-legend --plain); echo "$f"; [ -z "$f" ]'
check "UPDATE: the new version is marked as good" wait_for 200 root 'systemctl is-active boot-complete.target; journalctl -b --no-pager -u "greenboot*" | tail -5; ! grub2-editenv - list | grep -x "boot_success=0"'
check "UPDATE: the old version is still there to go back to" root "bootc status --json | jq -e --arg from $from '.status.rollback.image.imageDigest == \$from'"
root 'bootc status; cat ~tester/.local/state/myos/news-seen; grub2-editenv - list; df -h / /boot; journalctl -b -p warning --no-pager | tail -60; coredumpctl list --no-pager; restorecon -nRv /etc /var/lib 2>/dev/null | head' >"$out/update-4-after.txt" 2>&1
