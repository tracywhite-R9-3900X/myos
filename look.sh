k=$(ls /usr/lib/modules); i=/usr/lib/modules/$k/initramfs.img; kernel=$k
fail() { echo "FAIL $*"; }
sed -n '/^echo .omit_dracutmodules/,/97-myos-no-network.conf$/p' /install.sh >/tmp/omit.sh; cat /tmp/omit.sh; bash /tmp/omit.sh
driver=$(ls /usr/lib/firmware/nvidia 2>/dev/null | grep -E '^580' | head -1)
[[ -n "$driver" ]] && mv /usr/lib/firmware/nvidia/$driver /tmp/aside
lsinitrd $i >/tmp/old-files
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$k" --reproducible --add ostree --force /tmp/lean.img 2>&1 | grep -E "\[E\]|ERROR|FAILED"
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$k" --reproducible --add ostree --force /tmp/lean2.img >/dev/null 2>&1; sha256sum /tmp/lean.img /tmp/lean2.img
echo "$(stat -c %s $i) -> $(stat -c %s /tmp/lean.img) bytes"
lsinitrd /tmp/lean.img >/tmp/start-files
grep NetworkManager /tmp/start-files
sed -n '/^for needed in nvme/,/^done/p' /install.sh >/tmp/check.sh; cat /tmp/check.sh; . /tmp/check.sh
echo "== kernel modules gone, apart from network cards"
comm -23 <(grep -oE 'kernel/[^ ]*\.ko' /tmp/old-files | sort -u) <(grep -oE 'kernel/[^ ]*\.ko' /tmp/start-files | sort -u) | grep -v drivers/net/ | tr '\n' ' '
echo; echo "== other files gone"
comm -23 <(awk '{print $9}' /tmp/old-files | sort -u) <(awk '{print $9}' /tmp/start-files | sort -u) | grep -v "\.ko\|firmware" | tr '\n' ' ' | cut -c1-7000
echo; echo "== units"; comm -3 <(grep -oE 'system/[^ ]*\.(service|target|path|socket)' /tmp/old-files | sort -u) <(grep -oE 'system/[^ ]*\.(service|target|path|socket)' /tmp/start-files | sort -u) | tr '\n' ' '
