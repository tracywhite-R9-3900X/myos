# version: nvidia-lts
rpm -qd nvidia-driver nvidia-driver-common nvidia-kmod-common 2>/dev/null | head; cd /usr/share/doc/nvidia-driver
grep -rn -i -E "freez" . | sed 's/<[^>]*>//g' | cut -c1-400 | head -20
sed 's/<[^>]*>//g' html/powermanagement.html | grep -v '^ *$' | grep -n -i -A12 "systemd" | cut -c1-600 | head -120
cat /usr/bin/nvidia-sleep.sh /usr/lib/systemd/system-sleep/nvidia /usr/lib/systemd/system/nvidia-resume.service
rpm -q --changelog nvidia-driver | grep -i -B3 -E "systemd|sleep|freez|overr" | head -60
true
