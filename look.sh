k=$(ls /usr/lib/modules); d=/usr/lib/modules/$k
grep -E "MODULE_COMPRESS|MODULE_DECOMPRESS|MODULE_SIG|RD_ZSTD|RD_XZ" $d/config; kmod --version; cat /usr/lib/dracut/dracut.conf.d/*compress* 2>/dev/null; rpm -q dracut kmod zstd xz
find $d -path '*extra*' -name '*.ko*' -exec ls -l {} +
grep -n "xz\|zstd\|decompress" /usr/bin/dracut | head -40
mkdir -p /tmp/m; for f in $(find $d/extra -name '*.ko.xz'); do n=/tmp/m/$(basename ${f%.xz}); s=$(date +%s%N); xz -dc $f >$n; e=$(date +%s%N)
  zstd -q -19 -T0 -f $n -o $n.zst; s2=$(date +%s%N); zstd -qdc $n.zst >/dev/null; e2=$(date +%s%N)
  zstd -q -3 -f $n -o $n.3.zst; s3=$(date +%s%N); zstd -qdc $n.3.zst >/dev/null; e3=$(date +%s%N)
  echo "$(basename $f): $(stat -c %s $f) xz, $(stat -c %s $n) plain, $(stat -c %s $n.zst) zstd19, $(stat -c %s $n.3.zst) zstd3; unpack xz $(((e-s)/1000000)) ms, zstd $(((e2-s2)/1000000)) ms, zstd3 $(((e3-s3)/1000000)) ms"; done
nproc; grep -m1 "model name" /proc/cpuinfo
file /tmp/m/nvidia.ko 2>/dev/null; tail -c 60 /tmp/m/nvidia.ko | tr -c '[:print:]' .; echo; modinfo -F signer /tmp/m/nvidia.ko; modinfo -F signer /tmp/m/nvidia.ko.zst
grep -rn "nvidia" /usr/lib/modules-load.d /usr/lib/dracut/modules.d/*/ 2>/dev/null | head
grep -n "force_drivers" -A12 /usr/bin/dracut | head -60
