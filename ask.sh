echo "## start"
echo "# weak dependencies that did not come along"
rpm -qa --qf '[%{RECOMMENDS}\t%{=NAME}\n]' | sort -u | while IFS=$'\t' read -r w by; do case "$w" in "("*) echo "   complicated: $w ($by)"; continue;; esac; rpm -q --whatprovides "$w" >/dev/null 2>&1 || echo "$w ($by)"; done | sort -u | head -260
echo "# sockets and services that are on"; ls /usr/lib/systemd/system/{sockets,multi-user,sysinit,basic,network,graphical}.target.wants /etc/systemd/system/*.wants 2>/dev/null
echo "# sound rules"; ls /usr/lib/udev/rules.d | grep -i -E "alsa|sound"; ls /usr/share/alsa/ucm2 | head -40; grep -rl "BootSequence" /usr/share/alsa/ucm2 | wc -l
echo "# firewalld"; dnf5 -y install --setopt=install_weak_deps=False firewalld --assumeno 2>&1 | tail -30
echo "# others"; dnf5 -y install --setopt=install_weak_deps=False alsa-utils gvfs-fuse --assumeno 2>&1 | tail -20
