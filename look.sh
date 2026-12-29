
k=$(ls /usr/lib/modules); i=/usr/lib/modules/$k/initramfs.img
echo "== now: $(stat -c %s $i) bytes, kernel $(stat -c %s /usr/lib/modules/$k/vmlinuz)"; head -c 4 $i | xxd
grep -rs . /usr/lib/dracut/dracut.conf.d /etc/dracut.conf* | cut -c1-200
lsinitrd -m $i | tr '\n' ' '; echo
sizes() { lsinitrd --size $1 2>/dev/null | awk '$5+0>0 && $NF!~/^\.$/ {n=$NF; s=$5; split(n,p,"/"); g=p[1]"/"p[2]"/"p[3]; if(n~/modules\//){ m=n; sub(/.*kernel\//,"",m); split(m,q,"/"); g="kernel module "q[1]"/"q[2]"/"q[3]} if(n~/firmware\//){ m=n; sub(/.*firmware\//,"",m); split(m,q,"/"); g="firmware "q[1]} t[g]+=s} END{for(g in t) if(t[g]>700000) printf "%8.1f MB  %s\n", t[g]/1e6, g}' | sort -rn | head -45; }
echo "== by kind"; sizes $i
echo "== biggest"; lsinitrd --size $i 2>/dev/null | awk '$5 > 1500000 {printf "%.1f MB %s\n", $5 / 1000000, $NF}' | sort -rn | awk '!seen[$0]++' | head -30
omit="nfs iscsi fcoe fcoe-uefi nbd multipath network network-manager network-legacy systemd-networkd url-lib clevis clevis-pin-tang clevis-pin-sss clevis-pin-tpm2 clevis-pin-null cifs virtiofs qemu-net kernel-network-modules lunmask cms znet"
echo "== leaner"; s=$(date +%s)
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$k" --reproducible --add ostree --force --omit "$omit" /tmp/lean.img 2>&1 | grep -v -i "including\|^$" | tail -15
echo "$(($(date +%s)-s)) s, $(stat -c %s /tmp/lean.img) bytes"; lsinitrd -m /tmp/lean.img | tr '\n' ' '; echo; sizes /tmp/lean.img
time zstd -t $i 2>&1 | tail -1; time zstd -t /tmp/lean.img 2>&1 | tail -1
echo "== gone"; comm -23 <(lsinitrd --size $i 2>/dev/null | awk '{print $NF}' | sort -u) <(lsinitrd --size /tmp/lean.img 2>/dev/null | awk '{print $NF}' | sort -u) | grep -v "/$" | head -400 | tr '\n' ' ' | cut -c1-14000
